import 'dart:async';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

/// The stored group MMS conversations, and the bus that tells who shows them
/// what changed. Separate from [SmsRepository] as the two are on the core:
/// different tables, topics and events; only the list on screen is shared.
class GroupMmsRepository with AttachmentsDriftMapper, GroupMmsDriftMapper {
  GroupMmsRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  GroupMmsDao get _dao => _appDatabase.groupMmsDao;
  AttachmentsDao get _attachmentsDao => _appDatabase.attachmentsDao;

  final StreamController<GroupMmsEvent> _eventBus = StreamController.broadcast();
  Stream<GroupMmsEvent> get eventBus => _eventBus.stream;
  void _addEvent(GroupMmsEvent event) => _eventBus.add(event);

  Future<GroupMmsConversation?> getConversation(int conversationId) async {
    final data = await _dao.getConversationById(conversationId);
    return data != null ? groupMmsConversationFromDrift(data) : null;
  }

  /// Every stored conversation with its newest message left, again on every
  /// change to either. The message comes with its attachments: one of files
  /// alone is shown by them.
  Stream<List<(GroupMmsConversation, GroupMmsMessage?)>> watchConversationsWithLastMessages() {
    return _dao.watchConversationsWithLastMessage().asyncMap((rows) async {
      final attachments = await _attachmentsDao.getOfMessages(ConversationKindEnum.groupMms, [
        for (final (_, lastMessage) in rows) ?lastMessage?.id,
      ]);
      final byMessage = messageAttachmentsByMessage(ConversationKind.groupMms, attachments);
      return [
        for (final (conversation, lastMessage) in rows)
          (
            groupMmsConversationFromDrift(conversation),
            lastMessage != null
                ? groupMmsMessageFromDrift(lastMessage, attachments: byMessage[lastMessage.id] ?? const [])
                : null,
          ),
      ];
    });
  }

  Future<List<int>> getConversationIds() => _dao.getConversationIds();

  /// The conversation of exactly [phoneNumbers], ours included, in any order.
  Future<GroupMmsConversation?> findConversationByPhoneNumbers(Iterable<String> phoneNumbers) async {
    final data = await _dao.findConversationByPhoneNumbers(GroupMmsConversation.numbersKey(phoneNumbers));
    return data != null ? groupMmsConversationFromDrift(data) : null;
  }

  Future<void> upsertConversation(GroupMmsConversation conversation) async {
    await _dao.upsertConversation(groupMmsConversationToDrift(conversation));
    _addEvent(GroupMmsConversationUpdate(conversation));
  }

  Future<void> deleteConversationById(int conversationId) async {
    await _dao.deleteConversationById(conversationId);
    _addEvent(GroupMmsConversationRemove(conversationId));
  }

  /// Hides the history up to [clearedBefore] on this device, as the core does
  /// for the user; skipped for a conversation not stored yet.
  ///
  /// [deleted] says the user deleted the group just now, here or on another
  /// device. Otherwise the mark comes with a read of the group - a sync, a
  /// reconnect - and is news only when it took away messages this device
  /// held: a delete made elsewhere while this one was away. A mark that took
  /// nothing - a group read for the first time, or one that came back with a
  /// newer message - would only close the screen just opened on it and
  /// dismiss the notification that brought it back.
  Future<void> clearConversation(int conversationId, DateTime clearedBefore, {bool deleted = false}) async {
    if (!await _dao.conversationExists(conversationId)) return;
    final (:changed, :removed) = await _dao.clearConversation(conversationId, clearedBefore.microsecondsSinceEpoch);
    if (changed && (deleted || removed > 0)) _addEvent(GroupMmsConversationCleared(conversationId, clearedBefore));
  }

  /// The newest message of the conversation still stored, if any.
  Future<GroupMmsMessage?> getLastMessage(int conversationId) async {
    final rows = await _dao.getMessageHistory(conversationId, limit: 1, skipDeleted: true);
    return rows.isEmpty ? null : (await _withAttachments(rows)).single;
  }

  Future<ConversationUserSettings> getConversationUserSettings(int conversationId) async {
    final data = await _dao.getConversationUserSettings(conversationId);
    return data != null ? groupMmsUserSettingsFromDrift(data) : ConversationUserSettings.none;
  }

  Stream<Map<int, ConversationUserSettings>> watchConversationUserSettings() {
    return _dao.watchConversationUserSettings().map((rows) {
      return {for (final row in rows) row.conversationId: groupMmsUserSettingsFromDrift(row)};
    });
  }

  /// Stores the mute the core reported, off the bus and skipped for a
  /// conversation not stored yet, as [SmsRepository.upsertConversationMute].
  Future<void> upsertConversationMute(int conversationId, NotificationMute mute) {
    return _dao.transaction(() async {
      if (!await _dao.conversationExists(conversationId)) return;

      await _dao.upsertConversationNotificationMute(
        conversationId,
        muted: mute.muted,
        mutedUntilUsec: mute.mutedUntil?.microsecondsSinceEpoch,
      );
    });
  }

  Future<List<GroupMmsMessage>> getMessageHistory(
    int conversationId, {
    DateTime? from,
    DateTime? to,
    int limit = 100,
  }) async {
    final rows = await _dao.getMessageHistory(conversationId, from: from, to: to, limit: limit);
    return _withAttachments(rows);
  }

  /// The messages with their attachments, read by a query of their own over
  /// the ids of the page, as [ChatsRepository] reads them.
  Future<List<GroupMmsMessage>> _withAttachments(List<GroupMmsMessageData> rows) async {
    final attachments = await _attachmentsDao.getOfMessages(ConversationKindEnum.groupMms, rows.map((m) => m.id));
    final byMessage = messageAttachmentsByMessage(ConversationKind.groupMms, attachments);
    return [for (final row in rows) groupMmsMessageFromDrift(row, attachments: byMessage[row.id] ?? const [])];
  }

  Future<void> upsertMessage(GroupMmsMessage message) => upsertMessages([message]);

  /// Stores [messages] but those the user cleared away, with their
  /// attachments, and tells of the ones stored. The files of the attachments
  /// the stored messages no longer have are told of too, however the messages
  /// were stored.
  Future<List<GroupMmsMessage>> upsertMessages(Iterable<GroupMmsMessage> messages, {bool silent = false}) async {
    if (messages.isEmpty) return const [];
    final (:stored, :removedAttachments) = await _dao.upsertMessages(
      messages.map(groupMmsMessageToDrift),
      attachments: {for (final message in messages) message.id: ?groupMmsMessageAttachmentsToDrift(message)},
    );
    final storedIds = stored.map((m) => m.id).toSet();
    final kept = await _asStored(messages.where((m) => storedIds.contains(m.id)));
    if (removedAttachments.isNotEmpty) {
      _addEvent(GroupMmsAttachmentsRemove(messages.first.conversationId, removedAttachments));
    }
    if (!silent) {
      for (final message in kept) {
        _addEvent(GroupMmsMessageUpdate(message));
      }
    }
    return kept;
  }

  /// [messages] as they are now stored: one the core said nothing of files
  /// about is given the files stored for it, as [ChatsRepository] does.
  Future<List<GroupMmsMessage>> _asStored(Iterable<GroupMmsMessage> messages) async {
    final unknown = [
      for (final message in messages)
        if (message.knownAttachments == null) message.id,
    ];
    if (unknown.isEmpty) return messages.toList();
    final rows = await _attachmentsDao.getOfMessages(ConversationKindEnum.groupMms, unknown);
    final byMessage = messageAttachmentsByMessage(ConversationKind.groupMms, rows);
    return [
      for (final message in messages)
        if (message.knownAttachments != null)
          message
        else
          groupMmsMessageFromDrift(groupMmsMessageToDrift(message), attachments: byMessage[message.id] ?? const []),
    ];
  }

  Future<DateTime?> getSyncCursor(int conversationId, SmsSyncCursorType type) async {
    final data = await _dao.getSyncCursor(conversationId, SmsSyncCursorTypeEnum.values.byName(type.name));
    return data != null ? DateTime.fromMicrosecondsSinceEpoch(data.timestampUsec) : null;
  }

  Future<void> upsertSyncCursor(int conversationId, SmsSyncCursorType type, DateTime time) async {
    await _dao.upsertSyncCursor(
      GroupMmsMessageSyncCursorData(
        conversationId: conversationId,
        cursorType: SmsSyncCursorTypeEnum.values.byName(type.name),
        timestampUsec: time.microsecondsSinceEpoch,
      ),
    );
  }

  Stream<List<GroupMmsMessageReadCursor>> watchMessageReadCursors(int conversationId) {
    return _dao.watchMessageReadCursors(conversationId).map((rows) => rows.map(groupMmsReadCursorFromDrift).toList());
  }

  Future<void> upsertMessageReadCursor(GroupMmsMessageReadCursor cursor) async {
    final inserted = await _dao.upsertMessageReadCursor(
      GroupMmsMessageReadCursorData(
        conversationId: cursor.conversationId,
        tenantId: cursor.tenantId,
        userId: cursor.userId,
        timestampUsec: cursor.time.microsecondsSinceEpoch,
      ),
    );
    if (inserted != null) _addEvent(GroupMmsReadCursorUpdate(cursor));
  }

  /// Unread messages per conversation, counted from the user's own cursor of
  /// each (see [GroupMmsMessageReadCursorListExtension.userReadUntil]).
  Future<Map<int, int>> unreadCountPerConversation(String tenantId, String userId) async {
    final cursors = (await _dao.getReadCursorsOfUser(userId)).map(groupMmsReadCursorFromDrift);
    final readUntilUsec = <int, int>{};
    for (final conversationId in cursors.map((c) => c.conversationId).toSet()) {
      final readUntil = cursors.where((c) => c.conversationId == conversationId).userReadUntil(tenantId, userId);
      if (readUntil != null) readUntilUsec[conversationId] = readUntil.microsecondsSinceEpoch;
    }
    return _dao.unreadCountPerConversation(readUntilUsec);
  }

  Future<void> wipeData() => _dao.wipeData();
}
