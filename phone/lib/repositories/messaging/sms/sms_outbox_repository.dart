import 'package:rxdart/rxdart.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class SmsOutboxRepository with AttachmentsDriftMapper, SmsOutboxDriftMapper {
  SmsOutboxRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  SmsDao get _smsDao => _appDatabase.smsDao;
  AttachmentsDao get _attachmentsDao => _appDatabase.attachmentsDao;

  /// The messages waiting to be sent, each with its files as their rows say
  /// they stand, read by a query of their own over the entries, as
  /// [ChatsOutboxRepository.getChatOutboxMessages] reads them.
  Future<List<SmsOutboxMessageEntry>> getOutboxMessages() async {
    final entriesData = await _smsDao.getOutboxMessages();
    final files = await _attachmentsDao.getOutboxOfEntries(ConversationKindEnum.sms, entriesData.map((e) => e.idKey));
    final byEntry = outboxAttachmentsByEntry(ConversationKind.sms, files);
    return [
      for (final data in entriesData)
        smsOutboxMessageEntryFromDrift(data).copyWith(attachments: byEntry[data.idKey] ?? const []),
    ];
  }

  /// [getOutboxMessages], again on every change of an entry or of a file of
  /// one: the screen reads the progress of a file from here.
  Stream<List<SmsOutboxMessageEntry>> watchOutboxMessages() {
    return Rx.merge<void>([_smsDao.watchOutboxMessages(), _attachmentsDao.watchOutboxChanges()])
        .asyncMap((_) => getOutboxMessages());
  }

  /// Writes [entry]; its files are written only when they are new, and are
  /// the attachments outbox worker's from then on, as
  /// [ChatsOutboxRepository.upsertOutboxMessage] says.
  Future<void> upsertOutboxMessage(SmsOutboxMessageEntry entry) {
    return _smsDao.transaction(() async {
      await _smsDao.upsertOutboxMessage(smsOutboxMessageDataFromEntry(entry));
      await _attachmentsDao.insertOutboxRows([
        for (final file in entry.attachments) outboxAttachmentToDrift(ConversationKind.sms, entry.idKey, file),
      ]);
    });
  }

  /// Sends a failed [entry] again: a fresh set of attempts for the message
  /// and for its files, which go on from their last finished stages.
  Future<void> retryOutboxMessage(SmsOutboxMessageEntry entry) {
    return _smsDao.transaction(() async {
      await _smsDao.upsertOutboxMessage(smsOutboxMessageDataFromEntry(entry.retry()));
      await _attachmentsDao.retryOutboxOfEntry(ConversationKindEnum.sms, entry.idKey);
    });
  }

  /// Sends a failed [entry] again as the user changed it, with [files], as
  /// [ChatsOutboxRepository.replaceOutboxMessage] does: kept files go on from
  /// their last finished stages, or start over with [madeAgain], the rows of
  /// the files taken off are removed and answered, for their folders to be
  /// removed.
  Future<List<OutboxAttachment>> replaceOutboxMessage(
    SmsOutboxMessageEntry entry,
    List<OutboxAttachment> files, {
    bool madeAgain = false,
  }) {
    return _smsDao.transaction(() async {
      await _smsDao.upsertOutboxMessage(smsOutboxMessageDataFromEntry(entry.retry()));
      final removed = await _attachmentsDao.replaceOutboxOfEntry(ConversationKindEnum.sms, entry.idKey, [
        for (final file in files) outboxAttachmentToDrift(ConversationKind.sms, entry.idKey, file),
      ]);
      if (madeAgain) await _attachmentsDao.remakeOutboxOfEntry(ConversationKindEnum.sms, entry.idKey);
      return [
        for (final file in entry.attachments)
          if (removed.contains(file.id)) file,
      ];
    });
  }

  /// The uploads of [entry] go again: the core no longer has them. Answers
  /// how many there were.
  Future<int> forgetOutboxMessageUploads(SmsOutboxMessageEntry entry) {
    return _attachmentsDao.forgetUploadsOfEntry(ConversationKindEnum.sms, entry.idKey);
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

  /// Takes the files off every message not sent yet, as
  /// [ChatsOutboxRepository.dropOutboxFiles] does: a message with a text is
  /// left to go as its text, one of files alone is removed, and the rows
  /// removed are answered, for their folders to be removed.
  Future<List<OutboxAttachment>> dropOutboxFiles() {
    return _smsDao.transaction(() async {
      final removed = <OutboxAttachment>[];
      for (final entry in await getOutboxMessages()) {
        if (entry.attachments.isEmpty) continue;
        await _attachmentsDao.deleteOutboxRows(entry.attachments.map((file) => file.id));
        if (entry.content.trim().isEmpty) await _smsDao.deleteOutboxMessage(entry.idKey);
        removed.addAll(entry.attachments);
      }
      return removed;
    });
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
