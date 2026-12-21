import 'package:app_database/src/app_database.dart';
import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

part 'chats_dao.g.dart';

typedef ConversationDataWithLastMessage = (SmsConversationData conversation, SmsMessageData? lastMsg);

class ChatDataWithMembers {
  ChatDataWithMembers(this.chatData, this.members);

  final ChatData chatData;
  final List<ChatMemberData> members;
}

@DriftAccessor(
  tables: [
    ChatsTable,
    ChatMembersTable,
    ChatMessagesTable,
    ChatMessageSyncCursorTable,
    ChatMessageReadCursorTable,
    ChatUserSettingsTable,
    ChatOutboxMessageTable,
    ChatOutboxMessageEditTable,
    ChatOutboxMessageDeleteTable,
    ChatOutboxReadCursorsTable,
  ],
)
class ChatsDao extends DatabaseAccessor<AppDatabase> with _$ChatsDaoMixin {
  ChatsDao(super.db);

  // Chats

  Future<List<ChatData>> getAllChats() => select(chatsTable).get();

  Future<List<int>> getChatIds() {
    final q = customSelect('SELECT id FROM chats');
    return q.get().then((rows) => rows.map((row) => row.data['id'] as int).toList());
  }

  Future<int?> findDialogId(String participantId) async {
    var variables = [Variable.withString(ChatTypeEnum.direct.name), Variable.withString(participantId)];
    final query = customSelect('''
      SELECT c.id, c.type
      FROM chats c
      JOIN chat_members cm ON c.id = cm.chat_id
      WHERE c.type = ? AND cm.user_id = ?
    ''', variables: variables);
    final rows = await query.get();
    return rows.firstOrNull?.data.values.first;
  }

  Future<DateTime?> lastChatUpdatedAt() {
    final q = customSelect('SELECT MAX(updated_at_remote) FROM chats');
    return q.getSingle().then((row) {
      if (row.data.values.first == null) return null;
      final secEpoh = row.data.values.first as int;
      final millisEpoh = secEpoh * 1000;
      return DateTime.fromMillisecondsSinceEpoch(millisEpoh);
    });
  }

  Future<int> upsertChat(Insertable<ChatData> chat) {
    return into(chatsTable).insertOnConflictUpdate(chat);
  }

  Future<int> deleteChatById(int chatId) {
    return (delete(chatsTable)..where((t) => t.id.equals(chatId))).go();
  }

  // ChatMembers

  Future<List<ChatMemberData>> getChatMembersByChatId(int chatId) {
    return (select(chatMembersTable)..where((t) => t.chatId.equals(chatId))).get();
  }

  Future<int> upsertChatMember(Insertable<ChatMemberData> chatMember) {
    return into(chatMembersTable).insert(chatMember, mode: InsertMode.insertOrReplace);
  }

  Future<int> deleteChatMember(Insertable<ChatMemberData> chatMember) {
    return delete(chatMembersTable).delete(chatMember);
  }

  // ChatDataWithMembers
  Future<List<ChatDataWithMembers>> getAllChatsWithMembers() {
    final q = select(chatsTable).join([
      leftOuterJoin(chatMembersTable, chatMembersTable.chatId.equalsExp(chatsTable.id)),
    ])..orderBy([OrderingTerm(expression: chatsTable.updatedAtRemote, mode: OrderingMode.desc)]);

    return q.get().then((rows) {
      final chatData = <ChatData>[];
      final members = <ChatMemberData>[];
      for (final row in rows) {
        final chat = row.readTable(chatsTable);
        if (!chatData.contains(chat)) chatData.add(chat);

        final member = row.readTableOrNull(chatMembersTable);
        if (member != null) members.add(member);
      }
      return chatData.map((chat) {
        return ChatDataWithMembers(chat, members.where((m) => m.chatId == chat.id).toList());
      }).toList();
    });
  }

  /// Every chat with its members and its newest message not deleted, kept up
  /// to date: again on every change to the chats, their members or messages.
  Stream<List<(ChatDataWithMembers chatdata, ChatMessageData? lastMsg)>> watchChatsWithMembersAndLastMessage() {
    final latest = alias(chatMessagesTable, 'latest');
    final latestId = subqueryExpression<int>(
      selectOnly(latest)
        ..addColumns([latest.id])
        ..where(latest.chatId.equalsExp(chatsTable.id) & latest.deletedAtRemoteUsec.isNull())
        ..orderBy([OrderingTerm.desc(latest.createdAtRemoteUsec), OrderingTerm.desc(latest.id)])
        ..limit(1),
    );
    final query = select(chatsTable).join([
      leftOuterJoin(chatMessagesTable, chatMessagesTable.id.equalsExp(latestId)),
      leftOuterJoin(chatMembersTable, chatMembersTable.chatId.equalsExp(chatsTable.id)),
    ]);

    // One row per member: gathered back into one entry per chat.
    return query.watch().map((rows) {
      final chats = <int, (ChatData, ChatMessageData?, List<ChatMemberData>)>{};
      for (final row in rows) {
        final chat = row.readTable(chatsTable);
        final entry = chats.putIfAbsent(chat.id, () => (chat, row.readTableOrNull(chatMessagesTable), []));
        final member = row.readTableOrNull(chatMembersTable);
        if (member != null) entry.$3.add(member);
      }
      return [for (final (chat, last, members) in chats.values) (ChatDataWithMembers(chat, members), last)];
    });
  }

  Future<ChatDataWithMembers?> getChatWithMembers(int chatId) {
    final q = select(
      chatsTable,
    ).join([leftOuterJoin(chatMembersTable, chatMembersTable.chatId.equalsExp(chatsTable.id))]);
    q.where(chatsTable.id.equals(chatId));
    return q.get().then((rows) {
      ChatData? chatData;
      final members = <ChatMemberData>[];
      for (final row in rows) {
        final chatResult = row.readTableOrNull(chatsTable);
        if (chatResult != null) chatData = chatResult;

        final memberResult = row.readTableOrNull(chatMembersTable);
        if (memberResult != null) members.add(memberResult);
      }

      if (chatData == null) return null;
      return ChatDataWithMembers(chatData, members);
    });
  }

  Future upsertChatWithMembers(ChatDataWithMembers data) async {
    // Todo: replace with batch
    await transaction(() async {
      final currentChatMembers = await getChatMembersByChatId(data.chatData.id);
      final membersToDelete = currentChatMembers.where((m) => !data.members.any((newM) => newM.userId == m.userId));
      final membersToUpsert = data.members;
      await upsertChat(data.chatData);
      for (final member in membersToDelete) {
        await deleteChatMember(member);
      }
      for (final member in membersToUpsert) {
        await upsertChatMember(member);
      }
    });
  }

  // ChatMessages

  Future<ChatMessageData?> getMessageById(int id) {
    return (select(chatMessagesTable)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<ChatMessageData>> getMessageHistory(
    int chatId, {
    DateTime? from,
    DateTime? to,
    required int limit,
    skipDeleted = false,
  }) async {
    final q = select(chatMessagesTable);
    q.where((t) => t.chatId.equals(chatId));
    if (skipDeleted) q.where((t) => t.deletedAtRemoteUsec.isNull());
    if (from != null) q.where((t) => t.createdAtRemoteUsec.isSmallerThanValue(from.microsecondsSinceEpoch));
    if (to != null) q.where((t) => t.createdAtRemoteUsec.isBiggerOrEqualValue(to.microsecondsSinceEpoch));
    q.orderBy([(t) => OrderingTerm.desc(t.createdAtRemoteUsec), (t) => OrderingTerm.desc(t.id)]);
    q.limit(limit);
    return q.get();
  }

  /// Stores [chatMessage] with [attachments], its files as the core last sent
  /// them, and answers the ids of the attachments the message no longer has.
  /// The two are written in one transaction: a message is never read with the
  /// files of its earlier state. Null [attachments] - the core said nothing of
  /// files, as one of a release before them does - keeps those stored; an
  /// empty list removes them.
  Future<List<String>> upsertChatMessage(ChatMessageData chatMessage, {List<MessageAttachmentData>? attachments}) {
    return transaction(() async {
      await into(chatMessagesTable).insertOnConflictUpdate(chatMessage);
      final removed = attachments == null
          ? const <String>[]
          : await attachedDatabase.attachmentsDao.replaceOfMessage(
              ConversationKindEnum.chat,
              chatMessage.id,
              attachments,
            );
      await _settleOutbox([chatMessage]);
      return removed;
    });
  }

  /// As [upsertChatMessage] for several messages, [attachments] by message id;
  /// a message with no entry there keeps the attachments stored for it.
  Future<List<String>> upsertChatMessages(
    Iterable<ChatMessageData> chatMessages, {
    Map<int, List<MessageAttachmentData>> attachments = const {},
  }) {
    return transaction(() async {
      await batch((batch) => batch.insertAllOnConflictUpdate(chatMessagesTable, chatMessages));
      final removed = <String>[];
      for (final message in chatMessages) {
        final of = attachments[message.id];
        if (of == null) continue;
        removed.addAll(
          await attachedDatabase.attachmentsDao.replaceOfMessage(ConversationKindEnum.chat, message.id, of),
        );
      }
      await _settleOutbox(chatMessages);
      return removed;
    });
  }

  /// Drops the outbox entries [messages] - just stored, by whichever path -
  /// show to be carried out: the new message of the same idempotency key, an
  /// edit the message now carries, a delete of a message now deleted. The
  /// server can carry out a send whose answer never reaches the app; the entry
  /// would then be sent again, or marked failed, while the stored message
  /// already shows it done. Done here, as group MMS does it, so a message
  /// stored silently - a history page - settles its entries too.
  Future<void> _settleOutbox(Iterable<ChatMessageData> messages) async {
    final byId = {for (final m in messages) m.id: m};
    if (byId.isEmpty) return;

    await (delete(chatOutboxMessageTable)..where((t) => t.idKey.isIn(byId.values.map((m) => m.idKey)))).go();

    final edits = await (select(chatOutboxMessageEditTable)..where((t) => t.id.isIn(byId.keys))).get();
    // A deleted message has no text left to edit, and Core would write the
    // edit back onto it: the edit is over either way.
    final settledEdits = edits
        .where((e) {
          final m = byId[e.id]!;
          return m.content == e.newContent || m.deletedAtRemoteUsec != null;
        })
        .map((e) => e.id);
    await (delete(chatOutboxMessageEditTable)..where((t) => t.id.isIn(settledEdits))).go();

    final deleted = byId.values.where((m) => m.deletedAtRemoteUsec != null).map((m) => m.id);
    await (delete(chatOutboxMessageDeleteTable)..where((t) => t.id.isIn(deleted))).go();
  }

  // Message read cursors

  Future<ChatMessageReadCursorData?> upsertChatMessageReadCursor(ChatMessageReadCursorData chatMessageReadCursor) {
    return into(chatMessageReadCursorTable).insertReturningOrNull(
      chatMessageReadCursor,
      mode: InsertMode.insertOrReplace,
      onConflict: DoUpdate(
        (_) => chatMessageReadCursor,
        target: [chatMessageReadCursorTable.chatId, chatMessageReadCursorTable.userId],
        where: (old) => old.timestampUsec.isSmallerOrEqualValue(chatMessageReadCursor.timestampUsec),
      ),
    );
  }

  Future<ChatMessageReadCursorData?> getChatMessageReadCursor(int chatId, String userId) async {
    return (select(
      chatMessageReadCursorTable,
    )..where((t) => t.chatId.equals(chatId) & t.userId.equals(userId))).getSingleOrNull();
  }

  Stream<List<ChatMessageReadCursorData>> watchChatMessageReadCursors(int chatId) {
    return (select(chatMessageReadCursorTable)..where((t) => t.chatId.equals(chatId))).watch();
  }

  Future<Map<int, int>> unreadedCountPerChat(String userId) async {
    final result = <int, int>{};

    for (final chatId in await getChatIds()) {
      final readCursor = await getChatMessageReadCursor(chatId, userId);

      final amount = chatMessagesTable.id.count();
      var q = (selectOnly(chatMessagesTable)..addColumns([amount]));

      q.where(
        chatMessagesTable.chatId.equals(chatId) &
            chatMessagesTable.senderId.isNotValue(userId) &
            chatMessagesTable.deletedAtRemoteUsec.isNull() &
            chatMessagesTable.createdAtRemoteUsec.isBiggerThanValue(readCursor?.timestampUsec ?? 0),
      );

      final unreadMessages = await q.getSingle().then((data) => data.read(amount) ?? 0);
      result[chatId] = unreadMessages;
    }

    return result;
  }

  // Message sync cursors

  Future<ChatMessageSyncCursorData?> getChatMessageSyncCursor(int chatId, MessageSyncCursorTypeEnum cursorType) {
    return (select(
      chatMessageSyncCursorTable,
    )..where((t) => t.chatId.equals(chatId) & t.cursorType.equals(cursorType.name))).getSingleOrNull();
  }

  Future<int> upsertChatMessageSyncCursor(Insertable<ChatMessageSyncCursorData> chatMessageSyncCursor) {
    return into(chatMessageSyncCursorTable).insertOnConflictUpdate(chatMessageSyncCursor);
  }

  // Messages outbox

  Future<List<ChatOutboxMessageData>> getChatOutboxMessages() {
    return select(chatOutboxMessageTable).get();
  }

  Stream<List<ChatOutboxMessageData>> watchChatOutboxMessages() {
    return select(chatOutboxMessageTable).watch();
  }

  Future<int> upsertChatOutboxMessage(Insertable<ChatOutboxMessageData> chatOutboxMessage) {
    // A data class leaves its null fields out of an upsert, which would keep the
    // failure code of a failed entry sent again; it is written whole instead.
    final row = chatOutboxMessage is ChatOutboxMessageData ? chatOutboxMessage.toCompanion(false) : chatOutboxMessage;
    return into(chatOutboxMessageTable).insertOnConflictUpdate(row);
  }

  /// Writes the failed sends and the state of the outbox message [idKey] only
  /// if it is still there: an entry removed while its send was waiting for an
  /// answer - discarded by the user, or carried out as its stored copy shows -
  /// stays removed. Returns the number of rows written, 0 or 1.
  Future<int> updateChatOutboxMessageSending(
    String idKey,
    int sendAttempts,
    ChatOutboxDataState state, {
    String? failureCode,
  }) {
    return (update(chatOutboxMessageTable)..where((t) => t.idKey.equals(idKey))).write(
      ChatOutboxMessageDataCompanion(
        sendAttempts: Value(sendAttempts),
        state: Value(state),
        failureCode: Value(failureCode),
      ),
    );
  }

  Future<int> deleteChatOutboxMessage(String idKey) {
    return (delete(chatOutboxMessageTable)..where((t) => t.idKey.equals(idKey))).go();
  }

  // Message edits outbox

  Future<List<ChatOutboxMessageEditData>> getChatOutboxMessageEdits() {
    return select(chatOutboxMessageEditTable).get();
  }

  Stream<List<ChatOutboxMessageEditData>> watchChatOutboxMessageEdits() {
    return select(chatOutboxMessageEditTable).watch();
  }

  Future<int> upsertChatOutboxMessageEdit(Insertable<ChatOutboxMessageEditData> chatOutboxMessageEdit) {
    return into(chatOutboxMessageEditTable).insertOnConflictUpdate(chatOutboxMessageEdit);
  }

  /// As [updateChatOutboxMessageSending], for the edit of the message [id]
  /// to [newContent]. A later edit of the same message, made while this one
  /// was out, has its own text and is left alone: it has not been sent yet.
  Future<int> updateChatOutboxMessageEditSending(
    int id,
    String newContent,
    int sendAttempts,
    ChatOutboxDataState state,
  ) {
    return (update(chatOutboxMessageEditTable)..where((t) => t.id.equals(id) & t.newContent.equals(newContent))).write(
      ChatOutboxMessageEditDataCompanion(sendAttempts: Value(sendAttempts), state: Value(state)),
    );
  }

  Future<int> deleteChatOutboxMessageEdit(int id) {
    return (delete(chatOutboxMessageEditTable)..where((t) => t.id.equals(id))).go();
  }

  // Message deletes outbox

  Future<List<ChatOutboxMessageDeleteData>> getChatOutboxMessageDeletes() {
    return select(chatOutboxMessageDeleteTable).get();
  }

  Stream<List<ChatOutboxMessageDeleteData>> watchChatOutboxMessageDeletes() {
    return select(chatOutboxMessageDeleteTable).watch();
  }

  Future<int> upsertChatOutboxMessageDelete(Insertable<ChatOutboxMessageDeleteData> chatOutboxMessageDelete) {
    return into(chatOutboxMessageDeleteTable).insertOnConflictUpdate(chatOutboxMessageDelete);
  }

  /// As [updateChatOutboxMessageSending], for the delete of the message [id].
  Future<int> updateChatOutboxMessageDeleteSending(int id, int sendAttempts, ChatOutboxDataState state) {
    return (update(chatOutboxMessageDeleteTable)..where((t) => t.id.equals(id))).write(
      ChatOutboxMessageDeleteDataCompanion(sendAttempts: Value(sendAttempts), state: Value(state)),
    );
  }

  Future<int> deleteChatOutboxMessageDelete(int id) {
    return (delete(chatOutboxMessageDeleteTable)..where((t) => t.id.equals(id))).go();
  }

  // Read cursors outbox

  Future<ChatOutboxReadCursorData?> getChatOutboxReadCursor(int chatId) {
    return (select(chatOutboxReadCursorsTable)..where((t) => t.chatId.equals(chatId))).getSingleOrNull();
  }

  Stream<ChatOutboxReadCursorData?> watchChatOutboxReadCursor(int chatId) {
    return (select(chatOutboxReadCursorsTable)..where((t) => t.chatId.equals(chatId))).watchSingleOrNull();
  }

  Future<List<ChatOutboxReadCursorData>> getChatOutboxReadCursors() {
    return select(chatOutboxReadCursorsTable).get();
  }

  Stream<List<ChatOutboxReadCursorData>> watchChatOutboxReadCursors() {
    return select(chatOutboxReadCursorsTable).watch();
  }

  Future upsertChatOutboxReadCursor(ChatOutboxReadCursorData newCursor) async {
    return await into(chatOutboxReadCursorsTable).insert(
      newCursor,
      mode: InsertMode.insertOrReplace,
      onConflict: DoUpdate(
        (_) => newCursor,
        target: [chatOutboxReadCursorsTable.chatId],
        where: (old) => old.timestampUsec.isSmallerThanValue(newCursor.timestampUsec),
      ),
    );
  }

  /// Writes the count of failed sends of the outbox read cursor of [chatId].
  /// [upsertChatOutboxReadCursor] writes nothing for a cursor of the same
  /// time, so a failure counted through it would never be counted.
  Future<int> updateChatOutboxReadCursorAttempts(int chatId, int sendAttempts) {
    return (update(chatOutboxReadCursorsTable)..where((t) => t.chatId.equals(chatId))).write(
      ChatOutboxReadCursorDataCompanion(sendAttempts: Value(sendAttempts)),
    );
  }

  Future<int> deleteChatOutboxReadCursor(int chatId) {
    return (delete(chatOutboxReadCursorsTable)..where((t) => t.chatId.equals(chatId))).go();
  }

  // Service

  Future<void> wipeStaleDeletedChatMessagesData({int ttlSeconds = 60 * 60 * 24}) async {
    final staleTime = clock.now().subtract(Duration(seconds: ttlSeconds));
    await (delete(
      chatMessagesTable,
    )..where((t) => t.deletedAtRemoteUsec.isSmallerThanValue(staleTime.microsecondsSinceEpoch))).go();
  }

  // User settings

  Future<ChatUserSettingsData?> getChatUserSettings(int chatId) {
    return (select(chatUserSettingsTable)..where((t) => t.chatId.equals(chatId))).getSingleOrNull();
  }

  /// Every chat's settings, for the readers that have to know them all at
  /// once: the conversation list and the unread totals ask about chats they
  /// do not have open.
  Stream<List<ChatUserSettingsData>> watchChatUserSettings() {
    return select(chatUserSettingsTable).watch();
  }

  Future<bool> chatExists(int chatId) async {
    final q = selectOnly(chatsTable)
      ..addColumns([chatsTable.id])
      ..where(chatsTable.id.equals(chatId));
    return await q.getSingleOrNull() != null;
  }

  /// Writes the mute the core last reported, and nothing else.
  ///
  /// Only the two mute columns are touched, so a setting added to this table
  /// later is not clobbered by a mute arriving - the same mistake, one level
  /// down, that keeping the mute off the chat row avoids.
  ///
  /// Plain last-writer-wins, unlike the read cursors next door, which only
  /// move forward: a mute has no order to it. Returns whether anything
  /// changed. The same value arrives twice in the ordinary case - the device
  /// that made the change is also told about it on the personal topic, and a
  /// reconnect re-reads every conversation - and a caller has to know that
  /// nothing happened, or it announces a change that was not one.
  Future<bool> upsertChatNotificationMute(int chatId, {required bool muted, int? mutedUntilUsec}) async {
    final written = await into(chatUserSettingsTable).insertReturningOrNull(
      ChatUserSettingsDataCompanion.insert(
        chatId: Value(chatId),
        muted: Value(muted),
        mutedUntilUsec: Value(mutedUntilUsec),
      ),
      onConflict: DoUpdate(
        (_) => ChatUserSettingsDataCompanion(muted: Value(muted), mutedUntilUsec: Value(mutedUntilUsec)),
        // IS NOT, not <>: the expiry is nullable, and `NULL <> 1` is NULL in
        // SQL, which would read as "unchanged".
        where: (old) => old.muted.isNotValue(muted) | old.mutedUntilUsec.isNotExp(Variable(mutedUntilUsec)),
      ),
    );
    return written != null;
  }

  Future<void> wipeChatsData() async {
    await transaction(() async {
      await delete(chatsTable).go();
      await delete(chatMembersTable).go();
      await delete(chatMessagesTable).go();
      await delete(chatMessageSyncCursorTable).go();
      await delete(chatMessageReadCursorTable).go();
      await delete(chatUserSettingsTable).go();
    });
  }

  Future<void> wipeOutboxMessagesData() async {
    await transaction(() async {
      await delete(chatOutboxMessageTable).go();
      await delete(chatOutboxMessageEditTable).go();
      await delete(chatOutboxMessageDeleteTable).go();
      await delete(chatOutboxReadCursorsTable).go();
    });
  }
}
