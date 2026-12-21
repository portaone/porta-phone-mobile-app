import 'dart:async';

import 'package:rxdart/rxdart.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class ChatsOutboxRepository with AttachmentsDriftMapper, ChatsOutboxDriftMapper {
  ChatsOutboxRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  ChatsDao get _chatsDao => _appDatabase.chatsDao;
  AttachmentsDao get _attachmentsDao => _appDatabase.attachmentsDao;

  /// The messages waiting to be sent, each with its files as their rows say
  /// they stand. The files are read by a query of their own over the entries.
  Future<List<ChatOutboxMessageEntry>> getChatOutboxMessages() async {
    final entriesData = await _chatsDao.getChatOutboxMessages();
    final files = await _attachmentsDao.getOutboxOfEntries(ConversationKindEnum.chat, entriesData.map((e) => e.idKey));
    final byEntry = outboxAttachmentsByEntry(ConversationKind.chat, files);
    return [
      for (final data in entriesData)
        outboxMessageEntryFromDrift(data).copyWith(attachments: byEntry[data.idKey] ?? const []),
    ];
  }

  /// [getChatOutboxMessages], again on every change of an entry or of a file
  /// of one: the progress of a file is a change of its row, and the screen
  /// reads it from here as it reads the rest of an unsent message.
  Stream<List<ChatOutboxMessageEntry>> watchChatOutboxMessages() {
    return Rx.merge<void>([_chatsDao.watchChatOutboxMessages(), _attachmentsDao.watchOutboxChanges()])
        .asyncMap((_) => getChatOutboxMessages());
  }

  /// Writes [entry]; its files are written only when they are new. A file's
  /// row belongs to the attachments outbox worker from then on, which writes it one row
  /// at a time: writing an entry again never takes a row back.
  Future<void> upsertOutboxMessage(ChatOutboxMessageEntry entry) {
    return _chatsDao.transaction(() async {
      await _chatsDao.upsertChatOutboxMessage(outboxMessageEntryToDrift(entry));
      await _attachmentsDao.insertOutboxRows([
        for (final file in entry.attachments) outboxAttachmentToDrift(ConversationKind.chat, entry.idKey, file),
      ]);
    });
  }

  /// Sends a failed [entry] again: a fresh set of attempts for the message
  /// and for its files, which go on from their last finished stages.
  Future<void> retryOutboxMessage(ChatOutboxMessageEntry entry) {
    return _chatsDao.transaction(() async {
      await _chatsDao.upsertChatOutboxMessage(outboxMessageEntryToDrift(entry.retry()));
      await _attachmentsDao.retryOutboxOfEntry(ConversationKindEnum.chat, entry.idKey);
    });
  }

  /// Sends a failed [entry] again as the user changed it: with the text it
  /// has now and with [files], which are those of its files the user kept, in
  /// their new order, and files picked since. A kept file goes on from its
  /// last finished stage, so what is on the core already is not uploaded
  /// again; the rows of the files taken off are removed. Answers those, for
  /// their folders to be removed.
  ///
  /// With [madeAgain] the kept files start over instead, made again from the
  /// app's copies and uploaded again: for a message whose files share one
  /// size and that got more of them (`AttachmentsDao.remakeOutboxOfEntry`).
  Future<List<OutboxAttachment>> replaceOutboxMessage(
    ChatOutboxMessageEntry entry,
    List<OutboxAttachment> files, {
    bool madeAgain = false,
  }) {
    return _chatsDao.transaction(() async {
      await _chatsDao.upsertChatOutboxMessage(outboxMessageEntryToDrift(entry.retry()));
      final removed = await _attachmentsDao.replaceOutboxOfEntry(ConversationKindEnum.chat, entry.idKey, [
        for (final file in files) outboxAttachmentToDrift(ConversationKind.chat, entry.idKey, file),
      ]);
      if (madeAgain) await _attachmentsDao.remakeOutboxOfEntry(ConversationKindEnum.chat, entry.idKey);
      return [
        for (final file in entry.attachments)
          if (removed.contains(file.id)) file,
      ];
    });
  }

  /// The uploads of [entry] go again: the core no longer has them. Answers
  /// how many there were: none for a message that only passes on the files
  /// of another.
  Future<int> forgetOutboxMessageUploads(ChatOutboxMessageEntry entry) {
    return _attachmentsDao.forgetUploadsOfEntry(ConversationKindEnum.chat, entry.idKey);
  }

  /// Writes [entry]'s failed sends and state to the outbox message of its key,
  /// if that one is still there. The worker records a failure with it, so an
  /// entry removed while its send was waiting is not brought back.
  Future<int> updateOutboxMessageSending(ChatOutboxMessageEntry entry) {
    return _chatsDao.updateChatOutboxMessageSending(
      entry.idKey,
      entry.sendAttempts,
      _stateToDrift(entry.state),
      failureCode: entry.failureCode,
    );
  }

  Future<int> deleteOutboxMessage(String idKey) {
    return _chatsDao.deleteChatOutboxMessage(idKey);
  }

  /// Takes the files off every message not sent yet, waiting or failed: the
  /// core takes no attachments in this kind of conversation any more, so
  /// none of them could go. A message with a text is left as it stands, to go
  /// as its text; one of files alone is removed. Answers the rows removed,
  /// for their folders to be removed, as [replaceOutboxMessage] does.
  Future<List<OutboxAttachment>> dropOutboxFiles() {
    return _chatsDao.transaction(() async {
      final removed = <OutboxAttachment>[];
      for (final entry in await getChatOutboxMessages()) {
        if (entry.attachments.isEmpty) continue;
        await _attachmentsDao.deleteOutboxRows(entry.attachments.map((file) => file.id));
        if (entry.content.trim().isEmpty) await _chatsDao.deleteChatOutboxMessage(entry.idKey);
        removed.addAll(entry.attachments);
      }
      return removed;
    });
  }

  Future<List<ChatOutboxMessageEditEntry>> getChatOutboxMessageEdits() async {
    final entriesData = await _chatsDao.getChatOutboxMessageEdits();
    return entriesData.map(outboxMessageEditEntryFromDrift).toList();
  }

  Stream<List<ChatOutboxMessageEditEntry>> watchChatOutboxMessageEdits() {
    return _chatsDao.watchChatOutboxMessageEdits().map((entriesData) {
      return entriesData.map(outboxMessageEditEntryFromDrift).toList();
    });
  }

  Future<int> upsertOutboxMessageEdit(ChatOutboxMessageEditEntry entry) {
    final entryData = outboxMessageEditEntryToDrift(entry);
    return _chatsDao.upsertChatOutboxMessageEdit(entryData);
  }

  /// As [updateOutboxMessageSending], for an edit, and only while the stored
  /// edit is still [entry]'s text: a newer edit of the message is not marked
  /// by the failure of the one sent before it.
  Future<int> updateOutboxMessageEditSending(ChatOutboxMessageEditEntry entry) {
    return _chatsDao.updateChatOutboxMessageEditSending(
      entry.id,
      entry.newContent,
      entry.sendAttempts,
      _stateToDrift(entry.state),
    );
  }

  Future<int> deleteOutboxMessageEdit(int id) {
    return _chatsDao.deleteChatOutboxMessageEdit(id);
  }

  Future<List<ChatOutboxMessageDeleteEntry>> getChatOutboxMessageDeletes() async {
    final entriesData = await _chatsDao.getChatOutboxMessageDeletes();
    return entriesData.map(outboxMessageDeleteEntryFromDrift).toList();
  }

  Stream<List<ChatOutboxMessageDeleteEntry>> watchChatOutboxMessageDeletes() {
    return _chatsDao.watchChatOutboxMessageDeletes().map((entriesData) {
      return entriesData.map(outboxMessageDeleteEntryFromDrift).toList();
    });
  }

  Future<int> upsertOutboxMessageDelete(ChatOutboxMessageDeleteEntry entry) {
    final entryData = outboxMessageDeleteEntryToDrift(entry);
    return _chatsDao.upsertChatOutboxMessageDelete(entryData);
  }

  /// As [updateOutboxMessageSending], for a delete.
  Future<int> updateOutboxMessageDeleteSending(ChatOutboxMessageDeleteEntry entry) {
    return _chatsDao.updateChatOutboxMessageDeleteSending(entry.id, entry.sendAttempts, _stateToDrift(entry.state));
  }

  Future<int> deleteOutboxMessageDelete(int id) {
    return _chatsDao.deleteChatOutboxMessageDelete(id);
  }

  Future<ChatOutboxReadCursorEntry?> getOutboxReadCursor(int chatId) {
    return _chatsDao
        .getChatOutboxReadCursor(chatId)
        .then((data) => data != null ? outboxReadCursorEntryFromDrift(data) : null);
  }

  Stream<ChatOutboxReadCursorEntry?> watchOutboxReadCursor(int chatId) {
    return _chatsDao
        .watchChatOutboxReadCursor(chatId)
        .map((data) => data != null ? outboxReadCursorEntryFromDrift(data) : null);
  }

  Future<List<ChatOutboxReadCursorEntry>> getOutboxReadCursors() async {
    final entriesData = await _chatsDao.getChatOutboxReadCursors();
    return entriesData.map(outboxReadCursorEntryFromDrift).toList();
  }

  Stream<List<ChatOutboxReadCursorEntry>> watchOutboxReadCursors() {
    return _chatsDao.watchChatOutboxReadCursors().map((entriesData) {
      return entriesData.map(outboxReadCursorEntryFromDrift).toList();
    });
  }

  Future upsertOutboxReadCursor(ChatOutboxReadCursorEntry entry) {
    final entryData = outboxReadCursorEntryToDrift(entry);
    return _chatsDao.upsertChatOutboxReadCursor(entryData);
  }

  /// Counts a failed send of [entry], which [upsertOutboxReadCursor] would
  /// not: it moves a cursor only to a later time.
  Future<int> updateOutboxReadCursorAttempts(ChatOutboxReadCursorEntry entry) {
    return _chatsDao.updateChatOutboxReadCursorAttempts(entry.chatId, entry.sendAttempts);
  }

  Future<int> deleteOutboxReadCursor(int chatId) {
    return _chatsDao.deleteChatOutboxReadCursor(chatId);
  }

  ChatOutboxDataState _stateToDrift(ChatOutboxState state) => ChatOutboxDataState.values.byName(state.name);

  Future<void> wipeOutboxData() async {
    await _chatsDao.wipeOutboxMessagesData();
  }
}
