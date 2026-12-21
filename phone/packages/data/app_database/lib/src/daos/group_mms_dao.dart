import 'package:app_database/src/app_database.dart';
import 'package:drift/drift.dart';

part 'group_mms_dao.g.dart';

typedef GroupMmsConversationDataWithLastMessage = (GroupMmsConversationData conversation, GroupMmsMessageData? lastMsg);

@DriftAccessor(
  tables: [
    GroupMmsConversationsTable,
    GroupMmsConversationUserSettingsTable,
    GroupMmsMessagesTable,
    GroupMmsMessageSyncCursorTable,
    GroupMmsMessageReadCursorTable,
    GroupMmsOutboxMessagesTable,
    GroupMmsOutboxReadCursorsTable,
    UserSmsNumbersTable,
  ],
)
class GroupMmsDao extends DatabaseAccessor<AppDatabase> with _$GroupMmsDaoMixin {
  GroupMmsDao(super.db);

  // Conversations

  Future<GroupMmsConversationData?> getConversationById(int id) {
    return (select(groupMmsConversationsTable)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<int>> getConversationIds() {
    final q = selectOnly(groupMmsConversationsTable)..addColumns([groupMmsConversationsTable.id]);
    return q.map((row) => row.read(groupMmsConversationsTable.id)!).get();
  }

  /// The conversations with their newest message not deleted, kept up to date:
  /// again on every change to the conversations or their messages. A clear
  /// takes the messages away, so what is left is what the user may see.
  Stream<List<GroupMmsConversationDataWithLastMessage>> watchConversationsWithLastMessage() {
    final latest = alias(groupMmsMessagesTable, 'latest');
    final latestId = subqueryExpression<int>(
      selectOnly(latest)
        ..addColumns([latest.id])
        ..where(latest.conversationId.equalsExp(groupMmsConversationsTable.id) & latest.deletedAtRemoteUsec.isNull())
        ..orderBy([OrderingTerm.desc(latest.createdAtRemoteUsec), OrderingTerm.desc(latest.id)])
        ..limit(1),
    );
    final query = select(
      groupMmsConversationsTable,
    ).join([leftOuterJoin(groupMmsMessagesTable, groupMmsMessagesTable.id.equalsExp(latestId))]);

    return query.watch().map(
      (rows) => [
        for (final row in rows) (row.readTable(groupMmsConversationsTable), row.readTableOrNull(groupMmsMessagesTable)),
      ],
    );
  }

  /// The conversation of exactly this set of numbers, given as the table keeps it.
  Future<GroupMmsConversationData?> findConversationByPhoneNumbers(String phoneNumbers) {
    return (select(groupMmsConversationsTable)..where((t) => t.phoneNumbers.equals(phoneNumbers))).getSingleOrNull();
  }

  Future<int> upsertConversation(Insertable<GroupMmsConversationData> conversation) {
    return into(groupMmsConversationsTable).insertOnConflictUpdate(conversation);
  }

  Future<int> deleteConversationById(int id) {
    return (delete(groupMmsConversationsTable)..where((t) => t.id.equals(id))).go();
  }

  Future<bool> conversationExists(int conversationId) async {
    final q = selectOnly(groupMmsConversationsTable)
      ..addColumns([groupMmsConversationsTable.id])
      ..where(groupMmsConversationsTable.id.equals(conversationId));
    return await q.getSingleOrNull() != null;
  }

  // Messages

  Future<GroupMmsMessageData?> getMessageById(int id) {
    return (select(groupMmsMessagesTable)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<GroupMmsMessageData>> getMessageHistory(
    int conversationId, {
    DateTime? from,
    DateTime? to,
    required int limit,
    bool skipDeleted = false,
  }) async {
    final q = select(groupMmsMessagesTable);
    q.where((t) => t.conversationId.equals(conversationId));
    if (skipDeleted) q.where((t) => t.deletedAtRemoteUsec.isNull());
    if (from != null) q.where((t) => t.createdAtRemoteUsec.isSmallerThanValue(from.microsecondsSinceEpoch));
    if (to != null) q.where((t) => t.createdAtRemoteUsec.isBiggerOrEqualValue(to.microsecondsSinceEpoch));
    q.orderBy([(t) => OrderingTerm.desc(t.createdAtRemoteUsec), (t) => OrderingTerm.desc(t.id)]);
    q.limit(limit);
    return q.get();
  }

  /// Stores [messages] but those the user cleared away - written at or before
  /// the conversation's clear mark - and returns the ones stored. The core
  /// keeps cleared messages from the user, but a page or an update already on
  /// its way when the user cleared would bring them back.
  ///
  /// A stored message gets its [attachments] (by message id; one with no
  /// entry there keeps those stored for it) in the same transaction, as
  /// [ChatsDao.upsertChatMessages], and the ids of the attachments the stored
  /// messages no longer have are answered with them.
  Future<({List<GroupMmsMessageData> stored, List<String> removedAttachments})> upsertMessages(
    Iterable<GroupMmsMessageData> messages, {
    Map<int, List<MessageAttachmentData>> attachments = const {},
  }) {
    return transaction(() async {
      final conversationIds = messages.map((m) => m.conversationId).toSet();
      final settings = await (select(
        groupMmsConversationUserSettingsTable,
      )..where((t) => t.conversationId.isIn(conversationIds))).get();
      final marks = {for (final s in settings) s.conversationId: s.clearedBeforeUsec};

      final kept = messages.where((m) {
        final mark = marks[m.conversationId];
        return mark == null || m.createdAtRemoteUsec > mark;
      }).toList();
      await batch((batch) => batch.insertAllOnConflictUpdate(groupMmsMessagesTable, kept));
      final removedAttachments = <String>[];
      for (final message in kept) {
        final of = attachments[message.id];
        if (of == null) continue;
        removedAttachments.addAll(
          await attachedDatabase.attachmentsDao.replaceOfMessage(ConversationKindEnum.groupMms, message.id, of),
        );
      }

      // A stored message is the outbox entry it was sent as, carried out -
      // whichever way it arrived, a failed entry whose send did reach the core
      // included.
      final settled = kept.map((m) => m.idKey).nonNulls.toList();
      if (settled.isNotEmpty) {
        await (delete(groupMmsOutboxMessagesTable)..where((t) => t.idKey.isIn(settled))).go();
      }
      return (stored: kept, removedAttachments: removedAttachments);
    });
  }

  // Read cursors

  Future<GroupMmsMessageReadCursorData?> upsertMessageReadCursor(GroupMmsMessageReadCursorData cursor) {
    return into(groupMmsMessageReadCursorTable).insertReturningOrNull(
      cursor,
      mode: InsertMode.insertOrReplace,
      onConflict: DoUpdate(
        (_) => cursor,
        target: [
          groupMmsMessageReadCursorTable.conversationId,
          groupMmsMessageReadCursorTable.tenantId,
          groupMmsMessageReadCursorTable.userId,
        ],
        where: (old) => old.timestampUsec.isSmallerOrEqualValue(cursor.timestampUsec),
      ),
    );
  }

  /// The cursors with the user's id, of every tenant: which of them is the
  /// user's own is the app's to choose (see the read cursor model).
  Stream<List<GroupMmsMessageReadCursorData>> watchMessageReadCursors(int conversationId) {
    return (select(groupMmsMessageReadCursorTable)..where((t) => t.conversationId.equals(conversationId))).watch();
  }

  Future<List<GroupMmsMessageReadCursorData>> getReadCursorsOfUser(String userId) {
    return (select(groupMmsMessageReadCursorTable)..where((t) => t.userId.equals(userId))).get();
  }

  /// Unread messages per conversation: written by others, after [readUntilUsec]
  /// of the conversation (none read when absent). A message from any of the
  /// user's numbers is the user's own.
  Future<Map<int, int>> unreadCountPerConversation(Map<int, int> readUntilUsec) async {
    final userNumbers = (await select(userSmsNumbersTable).get()).map((e) => e.phoneNumber).toList();
    final result = <int, int>{};

    for (final conversationId in await getConversationIds()) {
      final amount = groupMmsMessagesTable.id.count();
      final q = selectOnly(groupMmsMessagesTable)..addColumns([amount]);
      q.where(
        groupMmsMessagesTable.conversationId.equals(conversationId) &
            groupMmsMessagesTable.fromPhoneNumber.isNotIn(userNumbers) &
            groupMmsMessagesTable.deletedAtRemoteUsec.isNull() &
            groupMmsMessagesTable.createdAtRemoteUsec.isBiggerThanValue(readUntilUsec[conversationId] ?? 0),
      );

      result[conversationId] = await q.getSingle().then((data) => data.read(amount) ?? 0);
    }

    return result;
  }

  // Sync cursors

  Future<GroupMmsMessageSyncCursorData?> getSyncCursor(int conversationId, SmsSyncCursorTypeEnum cursorType) {
    return (select(
      groupMmsMessageSyncCursorTable,
    )..where((t) => t.conversationId.equals(conversationId) & t.cursorType.equals(cursorType.name))).getSingleOrNull();
  }

  Future<int> upsertSyncCursor(Insertable<GroupMmsMessageSyncCursorData> cursor) {
    return into(groupMmsMessageSyncCursorTable).insertOnConflictUpdate(cursor);
  }

  // User settings

  Future<GroupMmsConversationUserSettingsData?> getConversationUserSettings(int conversationId) {
    return (select(
      groupMmsConversationUserSettingsTable,
    )..where((t) => t.conversationId.equals(conversationId))).getSingleOrNull();
  }

  Stream<List<GroupMmsConversationUserSettingsData>> watchConversationUserSettings() {
    return select(groupMmsConversationUserSettingsTable).watch();
  }

  /// Writes the mute the core last reported and returns whether anything
  /// changed, touching only the mute columns, as [SmsDao.upsertConversationNotificationMute] does.
  Future<bool> upsertConversationNotificationMute(
    int conversationId, {
    required bool muted,
    int? mutedUntilUsec,
  }) async {
    final written = await into(groupMmsConversationUserSettingsTable).insertReturningOrNull(
      GroupMmsConversationUserSettingsDataCompanion.insert(
        conversationId: Value(conversationId),
        muted: Value(muted),
        mutedUntilUsec: Value(mutedUntilUsec),
      ),
      onConflict: DoUpdate(
        (_) =>
            GroupMmsConversationUserSettingsDataCompanion(muted: Value(muted), mutedUntilUsec: Value(mutedUntilUsec)),
        // IS NOT, not <>: the expiry is nullable, and `NULL <> 1` is NULL.
        where: (old) => old.muted.isNotValue(muted) | old.mutedUntilUsec.isNotExp(Variable(mutedUntilUsec)),
      ),
    );
    return written != null;
  }

  /// Hides the history up to [clearedBeforeUsec] for good: the messages go,
  /// and so do the sync cursors, which would otherwise point into the removed
  /// history. A mark never moves back.
  ///
  /// Answers whether the mark was written and how many stored messages it
  /// took away: the core repeats the mark on every read of the conversation,
  /// and a mark that removed nothing on this device is no news to it.
  Future<({bool changed, int removed})> clearConversation(int conversationId, int clearedBeforeUsec) {
    return transaction(() async {
      final written = await into(groupMmsConversationUserSettingsTable).insertReturningOrNull(
        GroupMmsConversationUserSettingsDataCompanion.insert(
          conversationId: Value(conversationId),
          clearedBeforeUsec: Value(clearedBeforeUsec),
        ),
        onConflict: DoUpdate(
          (_) => GroupMmsConversationUserSettingsDataCompanion(clearedBeforeUsec: Value(clearedBeforeUsec)),
          where: (old) => old.clearedBeforeUsec.isNull() | old.clearedBeforeUsec.isSmallerThanValue(clearedBeforeUsec),
        ),
      );
      if (written == null) return (changed: false, removed: 0);

      final removed =
          await (delete(groupMmsMessagesTable)..where(
                (t) =>
                    t.conversationId.equals(conversationId) &
                    t.createdAtRemoteUsec.isSmallerOrEqualValue(clearedBeforeUsec),
              ))
              .go();
      await (delete(groupMmsMessageSyncCursorTable)..where((t) => t.conversationId.equals(conversationId))).go();
      return (changed: true, removed: removed);
    });
  }

  // Outbox messages

  /// Every outbox message, failed ones included: the screen shows those.
  Future<List<GroupMmsOutboxMessageData>> getOutboxMessages() {
    return select(groupMmsOutboxMessagesTable).get();
  }

  /// The outbox entry [idKey], or null when it is gone.
  Future<GroupMmsOutboxMessageData?> getOutboxMessage(String idKey) {
    return (select(groupMmsOutboxMessagesTable)..where((t) => t.idKey.equals(idKey))).getSingleOrNull();
  }

  Stream<List<GroupMmsOutboxMessageData>> watchOutboxMessages() {
    return select(groupMmsOutboxMessagesTable).watch();
  }

  Future<int> upsertOutboxMessage(Insertable<GroupMmsOutboxMessageData> entry) {
    // A data class leaves its null fields out of an upsert, which would keep the
    // failure code of a failed entry sent again; it is written whole instead.
    final row = entry is GroupMmsOutboxMessageData ? entry.toCompanion(false) : entry;
    return into(groupMmsOutboxMessagesTable).insertOnConflictUpdate(row);
  }

  Future<int> deleteOutboxMessage(String idKey) {
    return (delete(groupMmsOutboxMessagesTable)..where((t) => t.idKey.equals(idKey))).go();
  }

  /// Records the outcome of a send on the entry [idKey] and touches nothing
  /// else: the entry may have changed or gone meanwhile (its group removed,
  /// the user's discard), and an entry that is gone stays gone.
  Future<int> updateOutboxMessageSending(
    String idKey,
    int sendAttempts,
    ChatOutboxDataState state, {
    String? failureCode,
  }) {
    return (update(groupMmsOutboxMessagesTable)..where((t) => t.idKey.equals(idKey))).write(
      GroupMmsOutboxMessageDataCompanion(
        sendAttempts: Value(sendAttempts),
        state: Value(state),
        failureCode: Value(failureCode),
      ),
    );
  }

  // Outbox read cursors

  Future<List<GroupMmsOutboxReadCursorData>> getOutboxReadCursors() {
    return select(groupMmsOutboxReadCursorsTable).get();
  }

  Future<void> upsertOutboxReadCursor(GroupMmsOutboxReadCursorData newCursor) {
    return into(groupMmsOutboxReadCursorsTable).insert(
      newCursor,
      mode: InsertMode.insertOrReplace,
      onConflict: DoUpdate(
        (_) => newCursor,
        target: [groupMmsOutboxReadCursorsTable.conversationId],
        where: (old) => old.timestampUsec.isSmallerThanValue(newCursor.timestampUsec),
      ),
    );
  }

  /// Counts a failed send of the cursor; the upsert above would not, as it
  /// moves only to a later time.
  Future<int> updateOutboxReadCursorAttempts(int conversationId, int sendAttempts) {
    return (update(groupMmsOutboxReadCursorsTable)..where((t) => t.conversationId.equals(conversationId))).write(
      GroupMmsOutboxReadCursorDataCompanion(sendAttempts: Value(sendAttempts)),
    );
  }

  Future<int> deleteOutboxReadCursor(int conversationId) {
    return (delete(groupMmsOutboxReadCursorsTable)..where((t) => t.conversationId.equals(conversationId))).go();
  }

  Future<void> wipeData() {
    return transaction(() async {
      await delete(groupMmsConversationsTable).go();
      await delete(groupMmsMessagesTable).go();
      await delete(groupMmsMessageSyncCursorTable).go();
      await delete(groupMmsMessageReadCursorTable).go();
      await delete(groupMmsConversationUserSettingsTable).go();
    });
  }

  Future<void> wipeOutboxData() {
    return transaction(() async {
      await delete(groupMmsOutboxMessagesTable).go();
      await delete(groupMmsOutboxReadCursorsTable).go();
    });
  }
}
