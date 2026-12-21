import 'dart:async';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class SmsRepository with AttachmentsDriftMapper, SmsDriftMapper {
  SmsRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  SmsDao get _smsDao => _appDatabase.smsDao;
  AttachmentsDao get _attachmentsDao => _appDatabase.attachmentsDao;

  final StreamController<SmsEvent> _eventBus = StreamController.broadcast();
  Stream<SmsEvent> get eventBus => _eventBus.stream;
  void _addEvent(SmsEvent event) => _eventBus.add(event);

  Future<SmsConversation?> getConversation(int conversationId) async {
    final conversationData = await _smsDao.getConversationById(conversationId);
    if (conversationData == null) return null;
    return conversationFromDrift(conversationData);
  }

  Future<List<SmsConversation>> getConversations() async {
    final conversationsData = await _smsDao.getAllConversations();
    return conversationsData.map(conversationFromDrift).toList();
  }

  /// Every stored conversation with its newest message not deleted, again on
  /// every change to either. The message comes with its attachments: one of
  /// files alone is shown by them.
  Stream<List<(SmsConversation, SmsMessage?)>> watchConversationsWithLastMessages() {
    return _smsDao.watchConversationsWithLastMessage().asyncMap((rows) async {
      final attachments = await _attachmentsDao.getOfMessages(ConversationKindEnum.sms, [
        for (final (_, message) in rows) ?message?.id,
      ]);
      final byMessage = messageAttachmentsByMessage(ConversationKind.sms, attachments);
      return [
        for (final (conversation, message) in rows)
          (
            conversationFromDrift(conversation),
            message != null ? messageFromDrift(message, attachments: byMessage[message.id] ?? const []) : null,
          ),
      ];
    });
  }

  Future<List<int>> getConversationIds() async {
    return _smsDao.getConversationIds();
  }

  Future<SmsConversation?> findConversationByPhoneNumber(String phoneNumber) async {
    final conversationData = await _smsDao.findConversationByPhoneNumber(phoneNumber);
    return conversationData != null ? conversationFromDrift(conversationData) : null;
  }

  Future<SmsConversation?> findConversationBetweenNumbers(String firstNumber, String secondNumber) async {
    final conversationData = await _smsDao.findConversationBetweenNumbers(firstNumber, secondNumber);
    return conversationData != null ? conversationFromDrift(conversationData) : null;
  }

  Future<void> upsertConversation(SmsConversation conversation) async {
    final conversationData = conversationToDrift(conversation);
    await _smsDao.upsertConversation(conversationData);
    _addEvent(SmsConversationUpdate(conversation));
  }

  Future<void> deleteConversationById(int conversationId) async {
    await _smsDao.deleteConversationById(conversationId);
    _addEvent(SmsConversationRemove(conversationId));
  }

  /// What the user holds about [conversationId], or
  /// [ConversationUserSettings.none] when this client has not been told of
  /// anything.
  Future<ConversationUserSettings> getConversationUserSettings(int conversationId) async {
    final data = await _smsDao.getConversationUserSettings(conversationId);
    return data != null ? userSettingsFromDrift(data) : ConversationUserSettings.none;
  }

  /// Every conversation's user settings, keyed by conversation; one stream for
  /// the whole row, as on [ChatsRepository.watchChatUserSettings].
  Stream<Map<int, ConversationUserSettings>> watchConversationUserSettings() {
    return _smsDao.watchConversationUserSettings().map((rows) {
      return {for (final row in rows) row.conversationId: userSettingsFromDrift(row)};
    });
  }

  /// Stores the mute the core reported; kept out of [upsertConversation],
  /// skipped for a conversation not stored yet, and off the bus, for the
  /// reasons given on [ChatsRepository.upsertChatMute].
  Future<void> upsertConversationMute(int conversationId, NotificationMute mute) {
    return _smsDao.transaction(() async {
      if (!await _smsDao.conversationExists(conversationId)) return;

      await _smsDao.upsertConversationNotificationMute(
        conversationId,
        muted: mute.muted,
        mutedUntilUsec: mute.mutedUntil?.microsecondsSinceEpoch,
      );
    });
  }

  Future<SmsMessage?> getMessageById(int messageId) async {
    final messageData = await _smsDao.getMessageById(messageId);
    if (messageData == null) return null;
    return (await _withAttachments([messageData])).single;
  }

  Future<List<SmsMessage>> getMessageHistory(
    int conversationId, {
    DateTime? from,
    DateTime? to,
    int limit = 100,
  }) async {
    final messagesData = await _smsDao.getMessageHistory(conversationId, from: from, to: to, limit: limit);
    return _withAttachments(messagesData);
  }

  /// The messages with their attachments, read by a query of their own over
  /// the ids of the page, as [ChatsRepository] reads them.
  Future<List<SmsMessage>> _withAttachments(List<SmsMessageData> messagesData) async {
    final attachments = await _attachmentsDao.getOfMessages(ConversationKindEnum.sms, messagesData.map((m) => m.id));
    final byMessage = messageAttachmentsByMessage(ConversationKind.sms, attachments);
    return [for (final data in messagesData) messageFromDrift(data, attachments: byMessage[data.id] ?? const [])];
  }

  Future<void> upsertMessage(SmsMessage message, {bool silent = false}) async {
    final removed = await _smsDao.upsertMessage(
      messageToDrift(message),
      attachments: messageAttachmentsToDrift(message),
    );
    // Not silenced with the message: the files a deleted message leaves on
    // the device have to go however the message was stored.
    if (removed.isNotEmpty) _addEvent(SmsAttachmentsRemove(message.conversationId, removed));
    if (!silent) _addEvent(SmsMessageUpdate((await _asStored([message])).single));
  }

  /// Stores [messages] with their attachments and answers them as stored: one
  /// the core said nothing of files about comes back with the files stored
  /// for it.
  Future<List<SmsMessage>> upsertMessages(Iterable<SmsMessage> messages, {bool silent = false}) async {
    if (messages.isEmpty) return const [];
    final removed = await _smsDao.upsertMessages(
      messages.map(messageToDrift),
      attachments: {for (final message in messages) message.id: ?messageAttachmentsToDrift(message)},
    );
    if (removed.isNotEmpty) _addEvent(SmsAttachmentsRemove(messages.first.conversationId, removed));
    final stored = await _asStored(messages);
    if (!silent) {
      for (final message in stored) {
        _addEvent(SmsMessageUpdate(message));
      }
    }
    return stored;
  }

  /// [messages] as they are now stored: one the core said nothing of files
  /// about is given the files stored for it, so what a conversation shows and
  /// what the events tell do not lose files the store kept.
  Future<List<SmsMessage>> _asStored(Iterable<SmsMessage> messages) async {
    final unknown = [
      for (final message in messages)
        if (message.knownAttachments == null) message.id,
    ];
    if (unknown.isEmpty) return messages.toList();
    final rows = await _attachmentsDao.getOfMessages(ConversationKindEnum.sms, unknown);
    final byMessage = messageAttachmentsByMessage(ConversationKind.sms, rows);
    return [
      for (final message in messages)
        if (message.knownAttachments != null)
          message
        else
          messageFromDrift(messageToDrift(message), attachments: byMessage[message.id] ?? const []),
    ];
  }

  Future<SmsMessageSyncCursor?> getMessageSyncCursor(int conversationId, SmsSyncCursorType cursorType) async {
    final type = messageSyncCursorTypeEnumToDrift(cursorType);
    final data = await _smsDao.getSyncCursor(conversationId, type);
    if (data != null) return messageSyncCursorFromDrift(data);
    return null;
  }

  Future<void> upsertSmsMessageSyncCursor(SmsMessageSyncCursor cursor) async {
    final data = messageSyncCursorToDrift(cursor);
    await _smsDao.upsertSyncCursor(data);
  }

  Future<List<String>> getUserSmsNumbers() async {
    final data = await _smsDao.getUserSmsNumbers();
    return data.map((e) => e.phoneNumber).toList();
  }

  Stream<List<String>> watchUserSmsNumbers() {
    return _smsDao.watchUserSmsNumbers().map((event) => event.map((e) => e.phoneNumber).toList());
  }

  Future<void> upsertUserSmsNumbers(Iterable<String> numbers) async {
    final data = numbers.map((e) => UserSmsNumberData(phoneNumber: e)).toList();
    await _smsDao.upsertUserSmsNumbers(data);
  }

  Future<SmsMessageReadCursor?> getMessageReadCursor(int conversationId, String userId) async {
    final data = await _smsDao.getSmsMessageReadCursor(conversationId, userId);
    if (data != null) return messageReadCursorFromDrift(data);
    return null;
  }

  Stream<List<SmsMessageReadCursor>> watchMessageReadCursors(int conversationId) {
    return _smsDao
        .watchSmsMessageReadCursors(conversationId)
        .map((data) => data.map(messageReadCursorFromDrift).toList());
  }

  Future<void> upsertMessageReadCursor(SmsMessageReadCursor cursor) async {
    final data = SmsMessageReadCursorData(
      conversationId: cursor.conversationId,
      userId: cursor.userId,
      timestampUsec: cursor.time.microsecondsSinceEpoch,
    );

    final inserted = await _smsDao.upsertSmsMessageReadCursor(data);
    if (inserted != null) _addEvent(SmsReadCursorUpdate(cursor));
  }

  Future<Map<int, int>> unreadedCountPerConversation(String userId) {
    return _smsDao.unreadedCountPerConversation(userId);
  }

  Future<void> wipeData() async {
    await _smsDao.wipeData();
  }
}
