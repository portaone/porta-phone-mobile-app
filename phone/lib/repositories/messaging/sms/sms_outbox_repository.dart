import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class SmsOutboxRepository with SmsOutboxDriftMapper {
  SmsOutboxRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  SmsDao get _smsDao => _appDatabase.smsDao;

  Future<List<SmsOutboxMessageEntry>> getOutboxMessages() async {
    final entriesData = await _smsDao.getOutboxMessages();
    return entriesData.map(smsOutboxMessageEntryFromDrift).toList();
  }

  Stream<List<SmsOutboxMessageEntry>> watchOutboxMessages() {
    return _smsDao.watchOutboxMessages().map((entriesData) {
      return entriesData.map(smsOutboxMessageEntryFromDrift).toList();
    });
  }

  Future<int> upsertOutboxMessage(SmsOutboxMessageEntry entry) {
    final entryData = smsOutboxMessageDataFromEntry(entry);
    return _smsDao.upsertOutboxMessage(entryData);
  }

  /// Writes the count of sends and the state of [entry], if it is still in
  /// the outbox: one removed while its send waited for an answer stays
  /// removed, and the worker does not go on sending what the user threw away.
  Future<int> updateOutboxMessageSending(SmsOutboxMessageEntry entry) {
    return _smsDao.updateOutboxMessageSending(
      entry.idKey,
      entry.sendAttempts,
      smsOutboxStateToDrift(entry.state),
      failureCode: entry.failureCode,
    );
  }

  Future<int> deleteOutboxMessage(String idKey) {
    return _smsDao.deleteOutboxMessage(idKey);
  }

  Future<List<SmsOutboxMessageDeleteEntry>> getOutboxMessageDeletes() async {
    final entriesData = await _smsDao.getOutboxMessageDeletes();
    return entriesData.map(smsOutboxMessageDeleteEntryFromDrift).toList();
  }

  Stream<List<SmsOutboxMessageDeleteEntry>> watchOutboxMessageDeletes() {
    return _smsDao.watchOutboxMessageDeletes().map((entriesData) {
      return entriesData.map(smsOutboxMessageDeleteEntryFromDrift).toList();
    });
  }

  Future<int> upsertOutboxMessageDelete(SmsOutboxMessageDeleteEntry entry) {
    final entryData = smsOutboxMessageDeleteEntryToDrift(entry);
    return _smsDao.upsertOutboxMessageDelete(entryData);
  }

  /// As [updateOutboxMessageSending], for a delete.
  Future<int> updateOutboxMessageDeleteSending(SmsOutboxMessageDeleteEntry entry) {
    return _smsDao.updateOutboxMessageDeleteSending(entry.id, entry.sendAttempts, smsOutboxStateToDrift(entry.state));
  }

  Future<int> deleteOutboxMessageDelete(int id) {
    return _smsDao.deleteOutboxMessageDelete(id);
  }

  Future<SmsOutboxReadCursorEntry?> getOutboxReadCursor(int conversationId) async {
    final data = await _smsDao.getSmsOutboxReadCursor(conversationId);
    return data != null ? outboxReadCursorEntryFromDrift(data) : null;
  }

  Stream<SmsOutboxReadCursorEntry?> watchOutboxReadCursor(int conversationId) {
    return _smsDao.watchSmsOutboxReadCursor(conversationId).map((data) {
      return data != null ? outboxReadCursorEntryFromDrift(data) : null;
    });
  }

  Future<List<SmsOutboxReadCursorEntry>> getOutboxReadCursors() async {
    final entriesData = await _smsDao.getSmsOutboxReadCursors();
    return entriesData.map(outboxReadCursorEntryFromDrift).toList();
  }

  Stream<List<SmsOutboxReadCursorEntry>> watchOutboxReadCursors() {
    return _smsDao.watchSmsOutboxReadCursors().map((entriesData) {
      return entriesData.map(outboxReadCursorEntryFromDrift).toList();
    });
  }

  Future upsertOutboxReadCursor(SmsOutboxReadCursorEntry entry) {
    final entryData = outboxReadCursorEntryToDrift(entry);
    return _smsDao.upsertSmsOutboxReadCursor(entryData);
  }

  /// Counts a failed send of [entry], which [upsertOutboxReadCursor] would
  /// not: it moves a cursor only to a later time.
  Future<int> updateOutboxReadCursorAttempts(SmsOutboxReadCursorEntry entry) {
    return _smsDao.updateSmsOutboxReadCursorAttempts(entry.conversationId, entry.sendAttempts);
  }

  Future<int> deleteOutboxReadCursor(int conversationId) {
    return _smsDao.deleteSmsOutboxReadCursor(conversationId);
  }

  Future<void> wipeOutboxData() async {
    await _smsDao.wipeOutboxData();
  }
}
