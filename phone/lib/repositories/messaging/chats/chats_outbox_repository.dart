import 'dart:async';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class ChatsOutboxRepository with ChatsOutboxDriftMapper {
  ChatsOutboxRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  ChatsDao get _chatsDao => _appDatabase.chatsDao;

  Future<List<ChatOutboxMessageEntry>> getChatOutboxMessages() async {
    final entriesData = await _chatsDao.getChatOutboxMessages();
    return entriesData.map(outboxMessageEntryFromDrift).toList();
  }

  Stream<List<ChatOutboxMessageEntry>> watchChatOutboxMessages() {
    return _chatsDao.watchChatOutboxMessages().map((entriesData) {
      return entriesData.map(outboxMessageEntryFromDrift).toList();
    });
  }

  Future<int> upsertOutboxMessage(ChatOutboxMessageEntry entry) {
    final entryData = outboxMessageEntryToDrift(entry);
    return _chatsDao.upsertChatOutboxMessage(entryData);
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
