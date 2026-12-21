import 'package:app_database/src/app_database.dart';
import 'package:drift/drift.dart';

part 'sms_dao.g.dart';

@DriftAccessor(
  tables: [
    SmsConversationsTable,
    SmsConversationUserSettingsTable,
    SmsMessagesTable,
    SmsMessageSyncCursorTable,
    SmsMessageReadCursorTable,
    SmsOutboxMessagesTable,
    SmsOutboxMessageDeleteTable,
    SmsOutboxReadCursorsTable,
    UserSmsNumbersTable,
  ],
)
class SmsDao extends DatabaseAccessor<AppDatabase> with _$SmsDaoMixin {
  SmsDao(super.db);

  // Conversations

  Future<SmsConversationData?> getConversationById(int id) {
    return (select(smsConversationsTable)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<SmsConversationData>> getAllConversations() {
    return select(smsConversationsTable).get();
  }

  Future<List<int>> getConversationIds() {
    final q = customSelect('SELECT id FROM sms_conversations');
    return q.get().then((rows) => rows.map((row) => row.data['id'] as int).toList());
  }

  /// The conversations with their newest message not deleted, kept up to date:
  /// again on every change to the conversations or their messages.
  Stream<List<ConversationDataWithLastMessage>> watchConversationsWithLastMessage() {
    final latest = alias(smsMessagesTable, 'latest');
    final latestId = subqueryExpression<int>(
      selectOnly(latest)
        ..addColumns([latest.id])
        ..where(latest.conversationId.equalsExp(smsConversationsTable.id) & latest.deletedAtRemoteUsec.isNull())
        ..orderBy([OrderingTerm.desc(latest.createdAtRemoteUsec), OrderingTerm.desc(latest.id)])
        ..limit(1),
    );
    final query = select(
      smsConversationsTable,
    ).join([leftOuterJoin(smsMessagesTable, smsMessagesTable.id.equalsExp(latestId))]);

    return query.watch().map(
      (rows) => [for (final row in rows) (row.readTable(smsConversationsTable), row.readTableOrNull(smsMessagesTable))],
    );
  }

  Future<SmsConversationData?> findConversationByPhoneNumber(String phoneNumber) {
    return (select(smsConversationsTable)
          ..where((t) => t.firstPhoneNumber.equals(phoneNumber) | t.secondPhoneNumber.equals(phoneNumber)))
        .getSingleOrNull();
  }

  Future<SmsConversationData?> findConversationBetweenNumbers(String firstNumber, String secondNumber) {
    return (select(smsConversationsTable)..where(
          (t) =>
              t.firstPhoneNumber.isIn([firstNumber, secondNumber]) &
              t.secondPhoneNumber.isIn([firstNumber, secondNumber]),
        ))
        .getSingleOrNull();
  }

  Future<int> upsertConversation(Insertable<SmsConversationData> smsConversation) {
    return into(smsConversationsTable).insertOnConflictUpdate(smsConversation);
  }

  Future<int> deleteConversationById(int id) {
    return (delete(smsConversationsTable)..where((t) => t.id.equals(id))).go();
  }

  // Messages

  Future<SmsMessageData?> getMessageById(int id) {
    return (select(smsMessagesTable)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<SmsMessageData>> getMessageHistory(
    int conversationId, {
    DateTime? from,
    DateTime? to,
    required int limit,
    skipDeleted = false,
  }) async {
    final q = select(smsMessagesTable);
    q.where((t) => t.conversationId.equals(conversationId));
    if (skipDeleted) q.where((t) => t.deletedAtRemoteUsec.isNull());
    if (from != null) q.where((t) => t.createdAtRemoteUsec.isSmallerThanValue(from.microsecondsSinceEpoch));
    if (to != null) q.where((t) => t.createdAtRemoteUsec.isBiggerOrEqualValue(to.microsecondsSinceEpoch));
    q.orderBy([(t) => OrderingTerm.desc(t.createdAtRemoteUsec), (t) => OrderingTerm.desc(t.id)]);
    q.limit(limit);
    return q.get();
  }

  /// Stores [smsMessage] with [attachments], its files as the core last sent
  /// them, and answers the ids of the attachments the message no longer has,
  /// in one transaction as [ChatsDao.upsertChatMessage]; null [attachments]
  /// keeps those stored, as there.
  Future<List<String>> upsertMessage(SmsMessageData smsMessage, {List<MessageAttachmentData>? attachments}) {
    return transaction(() async {
      await into(smsMessagesTable).insertOnConflictUpdate(smsMessage);
      final removed = attachments == null
          ? const <String>[]
          : await attachedDatabase.attachmentsDao.replaceOfMessage(
              ConversationKindEnum.sms,
              smsMessage.id,
              attachments,
            );
      await _settleOutbox([smsMessage]);
      return removed;
    });
  }

  /// As [upsertMessage] for several messages, [attachments] by message id; a
  /// message with no entry there keeps the attachments stored for it.
  Future<List<String>> upsertMessages(
    Iterable<SmsMessageData> smsMessages, {
    Map<int, List<MessageAttachmentData>> attachments = const {},
  }) {
    return transaction(() async {
      await batch((batch) => batch.insertAllOnConflictUpdate(smsMessagesTable, smsMessages));
      final removed = <String>[];
      for (final message in smsMessages) {
        final of = attachments[message.id];
        if (of == null) continue;
        removed.addAll(
          await attachedDatabase.attachmentsDao.replaceOfMessage(ConversationKindEnum.sms, message.id, of),
        );
      }
      await _settleOutbox(smsMessages);
      return removed;
    });
  }

  /// Drops the outbox entries [messages] - just stored, by whichever path -
  /// show to be carried out: the new message of the same idempotency key and
  /// a delete of a message now deleted, as chats and group MMS do. A message
  /// stored silently - a history page - settles its entries too.
  Future<void> _settleOutbox(Iterable<SmsMessageData> messages) async {
    if (messages.isEmpty) return;

    await (delete(smsOutboxMessagesTable)..where((t) => t.idKey.isIn(messages.map((m) => m.idKey)))).go();

    final deleted = messages.where((m) => m.deletedAtRemoteUsec != null).map((m) => m.id);
    await (delete(smsOutboxMessageDeleteTable)..where((t) => t.id.isIn(deleted))).go();
  }

  // Message read cursors

  Future<SmsMessageReadCursorData?> upsertSmsMessageReadCursor(SmsMessageReadCursorData smsMessageReadCursor) {
    return into(smsMessageReadCursorTable).insertReturningOrNull(
      smsMessageReadCursor,
      mode: InsertMode.insertOrReplace,
      onConflict: DoUpdate(
        (_) => smsMessageReadCursor,
        target: [smsMessageReadCursorTable.conversationId, smsMessageReadCursorTable.userId],
        where: (old) => old.timestampUsec.isSmallerOrEqualValue(smsMessageReadCursor.timestampUsec),
      ),
    );
  }

  Future<SmsMessageReadCursorData?> getSmsMessageReadCursor(int conversationId, String userId) async {
    return (select(
      smsMessageReadCursorTable,
    )..where((t) => t.conversationId.equals(conversationId) & t.userId.equals(userId))).getSingleOrNull();
  }

  Stream<List<SmsMessageReadCursorData>> watchSmsMessageReadCursors(int conversationId) {
    return (select(smsMessageReadCursorTable)..where((t) => t.conversationId.equals(conversationId))).watch();
  }

  Future<Map<int, int>> unreadedCountPerConversation(String userId) async {
    final userNumbers = (await getUserSmsNumbers()).map((e) => e.phoneNumber).toList();
    final result = <int, int>{};

    for (final conversationId in await getConversationIds()) {
      final readCursor = await getSmsMessageReadCursor(conversationId, userId);

      final amount = smsMessagesTable.id.count();
      final q = (selectOnly(smsMessagesTable)..addColumns([amount]));

      q.where(
        smsMessagesTable.conversationId.equals(conversationId) &
            smsMessagesTable.fromPhoneNumber.isNotIn(userNumbers) &
            smsMessagesTable.deletedAtRemoteUsec.isNull() &
            smsMessagesTable.createdAtRemoteUsec.isBiggerThanValue(readCursor?.timestampUsec ?? 0),
      );

      final unreadMessages = await q.getSingle().then((data) => data.read(amount) ?? 0);
      result[conversationId] = unreadMessages;
    }

    return result;
  }

  // Sync cursors

  Future<SmsMessageSyncCursorData?> getSyncCursor(int conversationId, SmsSyncCursorTypeEnum cursorType) {
    return (select(
      smsMessageSyncCursorTable,
    )..where((t) => t.conversationId.equals(conversationId) & t.cursorType.equals(cursorType.name))).getSingleOrNull();
  }

  Future<int> upsertSyncCursor(Insertable<SmsMessageSyncCursorData> smsMessageSyncCursor) {
    return into(smsMessageSyncCursorTable).insertOnConflictUpdate(smsMessageSyncCursor);
  }

  // Outbox messages

  Future<List<SmsOutboxMessageData>> getOutboxMessages() {
    return select(smsOutboxMessagesTable).get();
  }

  /// The outbox entry [idKey], or null when it is gone.
  Future<SmsOutboxMessageData?> getOutboxMessage(String idKey) {
    return (select(smsOutboxMessagesTable)..where((t) => t.idKey.equals(idKey))).getSingleOrNull();
  }

  Stream<List<SmsOutboxMessageData>> watchOutboxMessages() {
    return select(smsOutboxMessagesTable).watch();
  }

  Future<int> upsertOutboxMessage(Insertable<SmsOutboxMessageData> smsOutboxMessage) {
    // A data class leaves its null fields out of an upsert, which would keep the
    // failure code of a failed entry sent again; it is written whole instead.
    final row = smsOutboxMessage is SmsOutboxMessageData ? smsOutboxMessage.toCompanion(false) : smsOutboxMessage;
    return into(smsOutboxMessagesTable).insertOnConflictUpdate(row);
  }

  /// Writes the count of sends and the state of the entry [idKey], if it is
  /// still there: one removed while its send waited for an answer stays
  /// removed, which writing the whole entry back would undo.
  Future<int> updateOutboxMessageSending(
    String idKey,
    int sendAttempts,
    ChatOutboxDataState state, {
    String? failureCode,
  }) {
    return (update(smsOutboxMessagesTable)..where((t) => t.idKey.equals(idKey))).write(
      SmsOutboxMessageDataCompanion(
        sendAttempts: Value(sendAttempts),
        state: Value(state),
        failureCode: Value(failureCode),
      ),
    );
  }

  Future<int> deleteOutboxMessage(String idKey) {
    return (delete(smsOutboxMessagesTable)..where((t) => t.idKey.equals(idKey))).go();
  }

  // Outbox message deletes

  Future<List<SmsOutboxMessageDeleteData>> getOutboxMessageDeletes() {
    return select(smsOutboxMessageDeleteTable).get();
  }

  Stream<List<SmsOutboxMessageDeleteData>> watchOutboxMessageDeletes() {
    return select(smsOutboxMessageDeleteTable).watch();
  }

  Future<int> upsertOutboxMessageDelete(Insertable<SmsOutboxMessageDeleteData> smsOutboxMessageDelete) {
    return into(smsOutboxMessageDeleteTable).insertOnConflictUpdate(smsOutboxMessageDelete);
  }

  /// As [updateOutboxMessageSending], for the delete of the message [id].
  Future<int> updateOutboxMessageDeleteSending(int id, int sendAttempts, ChatOutboxDataState state) {
    return (update(smsOutboxMessageDeleteTable)..where((t) => t.id.equals(id))).write(
      SmsOutboxMessageDeleteDataCompanion(sendAttempts: Value(sendAttempts), state: Value(state)),
    );
  }

  Future<int> deleteOutboxMessageDelete(int id) {
    return (delete(smsOutboxMessageDeleteTable)..where((t) => t.id.equals(id))).go();
  }

  // Read cursors outbox

  Future<SmsOutboxReadCursorData?> getSmsOutboxReadCursor(int conversationId) {
    return (select(smsOutboxReadCursorsTable)..where((t) => t.conversationId.equals(conversationId))).getSingleOrNull();
  }

  Stream<SmsOutboxReadCursorData?> watchSmsOutboxReadCursor(int conversationId) {
    return (select(
      smsOutboxReadCursorsTable,
    )..where((t) => t.conversationId.equals(conversationId))).watchSingleOrNull();
  }

  Future<List<SmsOutboxReadCursorData>> getSmsOutboxReadCursors() {
    return select(smsOutboxReadCursorsTable).get();
  }

  Stream<List<SmsOutboxReadCursorData>> watchSmsOutboxReadCursors() {
    return select(smsOutboxReadCursorsTable).watch();
  }

  Future upsertSmsOutboxReadCursor(SmsOutboxReadCursorData newCursor) async {
    return await into(smsOutboxReadCursorsTable).insert(
      newCursor,
      mode: InsertMode.insertOrReplace,
      onConflict: DoUpdate(
        (_) => newCursor,
        target: [smsOutboxReadCursorsTable.conversationId],
        where: (old) => old.timestampUsec.isSmallerThanValue(newCursor.timestampUsec),
      ),
    );
  }

  /// Writes the count of failed sends of the outbox read cursor of
  /// [conversationId]. [upsertSmsOutboxReadCursor] writes nothing for a cursor
  /// of the same time, so a failure counted through it would never be counted.
  Future<int> updateSmsOutboxReadCursorAttempts(int conversationId, int sendAttempts) {
    return (update(smsOutboxReadCursorsTable)..where((t) => t.conversationId.equals(conversationId))).write(
      SmsOutboxReadCursorDataCompanion(sendAttempts: Value(sendAttempts)),
    );
  }

  Future<int> deleteSmsOutboxReadCursor(int conversationId) {
    return (delete(smsOutboxReadCursorsTable)..where((t) => t.conversationId.equals(conversationId))).go();
  }

  // User sms numbers

  Future<List<UserSmsNumberData>> getUserSmsNumbers() {
    return select(userSmsNumbersTable).get();
  }

  Stream<List<UserSmsNumberData>> watchUserSmsNumbers() {
    return select(userSmsNumbersTable).watch();
  }

  Future upsertUserSmsNumbers(Iterable<UserSmsNumberData> userSmsNumbers) async {
    return batch((batch) {
      batch.deleteWhere(userSmsNumbersTable, (t) => t.phoneNumber.isNotIn(userSmsNumbers.map((e) => e.phoneNumber)));
      batch.insertAllOnConflictUpdate(userSmsNumbersTable, userSmsNumbers);
    });
  }

  // User settings

  Future<SmsConversationUserSettingsData?> getConversationUserSettings(int conversationId) {
    return (select(
      smsConversationUserSettingsTable,
    )..where((t) => t.conversationId.equals(conversationId))).getSingleOrNull();
  }

  /// Every conversation's settings, for readers that ask about conversations
  /// they do not have open - the list and the unread totals.
  Stream<List<SmsConversationUserSettingsData>> watchConversationUserSettings() {
    return select(smsConversationUserSettingsTable).watch();
  }

  Future<bool> conversationExists(int conversationId) async {
    final q = selectOnly(smsConversationsTable)
      ..addColumns([smsConversationsTable.id])
      ..where(smsConversationsTable.id.equals(conversationId));
    return await q.getSingleOrNull() != null;
  }

  /// Writes the mute the core last reported and nothing else, and returns
  /// whether anything changed; see [ChatsDao.upsertChatNotificationMute] for
  /// why only two columns are touched and why the answer matters.
  Future<bool> upsertConversationNotificationMute(
    int conversationId, {
    required bool muted,
    int? mutedUntilUsec,
  }) async {
    final written = await into(smsConversationUserSettingsTable).insertReturningOrNull(
      SmsConversationUserSettingsDataCompanion.insert(
        conversationId: Value(conversationId),
        muted: Value(muted),
        mutedUntilUsec: Value(mutedUntilUsec),
      ),
      onConflict: DoUpdate(
        (_) => SmsConversationUserSettingsDataCompanion(muted: Value(muted), mutedUntilUsec: Value(mutedUntilUsec)),
        // IS NOT, not <>: the expiry is nullable, and `NULL <> 1` is NULL in
        // SQL, which would read as "unchanged".
        where: (old) => old.muted.isNotValue(muted) | old.mutedUntilUsec.isNotExp(Variable(mutedUntilUsec)),
      ),
    );
    return written != null;
  }

  Future<void> wipeData() async {
    await transaction(() async {
      await delete(smsConversationsTable).go();
      await delete(smsMessagesTable).go();
      await delete(smsOutboxMessagesTable).go();
      await delete(smsMessageSyncCursorTable).go();
      await delete(smsMessageReadCursorTable).go();
      await delete(smsConversationUserSettingsTable).go();
    });
  }

  Future<void> wipeOutboxData() async {
    await transaction(() async {
      await delete(smsOutboxMessagesTable).go();
      await delete(smsOutboxMessageDeleteTable).go();
      await delete(smsOutboxReadCursorsTable).go();
    });
  }
}
