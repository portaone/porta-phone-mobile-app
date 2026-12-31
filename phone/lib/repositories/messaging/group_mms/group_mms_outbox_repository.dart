import 'package:rxdart/rxdart.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

/// Group messages and read cursors written while offline, until the outbox
/// worker sends them.
class GroupMmsOutboxRepository with AttachmentsDriftMapper, GroupMmsOutboxDriftMapper {
  GroupMmsOutboxRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  GroupMmsDao get _dao => _appDatabase.groupMmsDao;
  AttachmentsDao get _attachmentsDao => _appDatabase.attachmentsDao;

  /// The messages waiting to be sent, each with its files as their rows say
  /// they stand, read by a query of their own over the entries, as
  /// [ChatsOutboxRepository.getChatOutboxMessages] reads them.
  Future<List<GroupMmsOutboxMessageEntry>> getOutboxMessages() async {
    final rows = await _dao.getOutboxMessages();
    final files = await _attachmentsDao.getOutboxOfEntries(ConversationKindEnum.groupMms, rows.map((e) => e.idKey));
    final byEntry = outboxAttachmentsByEntry(ConversationKind.groupMms, files);
    return [
      for (final row in rows) groupMmsOutboxMessageFromDrift(row).copyWith(attachments: byEntry[row.idKey] ?? const []),
    ];
  }

  /// [getOutboxMessages], again on every change of an entry or of a file of
  /// one: the screen reads the progress of a file from here.
  Stream<List<GroupMmsOutboxMessageEntry>> watchOutboxMessages() {
    return Rx.merge<void>([_dao.watchOutboxMessages(), _attachmentsDao.watchOutboxChanges()])
        .asyncMap((_) => getOutboxMessages());
  }

  /// Writes [entry]; its files are written only when they are new, and are
  /// the attachments outbox worker's from then on, as
  /// [ChatsOutboxRepository.upsertOutboxMessage] says.
  Future<void> upsertOutboxMessage(GroupMmsOutboxMessageEntry entry) {
    return _dao.transaction(() async {
      await _dao.upsertOutboxMessage(groupMmsOutboxMessageToDrift(entry));
      await _attachmentsDao.insertOutboxRows([
        for (final file in entry.attachments) outboxAttachmentToDrift(ConversationKind.groupMms, entry.idKey, file),
      ]);
    });
  }

  Future<int> deleteOutboxMessage(String idKey) => _dao.deleteOutboxMessage(idKey);

  /// Takes the files off every message not sent yet, as
  /// [ChatsOutboxRepository.dropOutboxFiles] does: a message with a text is
  /// left to go as its text, one of files alone is removed, and the rows
  /// removed are answered, for their folders to be removed.
  Future<List<OutboxAttachment>> dropOutboxFiles() {
    return _dao.transaction(() async {
      final removed = <OutboxAttachment>[];
      for (final entry in await getOutboxMessages()) {
        if (entry.attachments.isEmpty) continue;
        await _attachmentsDao.deleteOutboxRows(entry.attachments.map((file) => file.id));
        if (entry.content.trim().isEmpty) await _dao.deleteOutboxMessage(entry.idKey);
        removed.addAll(entry.attachments);
      }
      return removed;
    });
  }

  /// Sends a failed message again: a fresh set of attempts for the message
  /// and for its files, which go on from their last finished stages.
  Future<void> retryOutboxMessage(GroupMmsOutboxMessageEntry entry) {
    return _dao.transaction(() async {
      await _dao.upsertOutboxMessage(groupMmsOutboxMessageToDrift(entry.retry()));
      await _attachmentsDao.retryOutboxOfEntry(ConversationKindEnum.groupMms, entry.idKey);
    });
  }

  /// Sends a failed [entry] again as the user changed it, with [files], as
  /// [ChatsOutboxRepository.replaceOutboxMessage] does: kept files go on from
  /// their last finished stages, or start over with [madeAgain], the rows of
  /// the files taken off are removed and answered, for their folders to be
  /// removed.
  Future<List<OutboxAttachment>> replaceOutboxMessage(
    GroupMmsOutboxMessageEntry entry,
    List<OutboxAttachment> files, {
    bool madeAgain = false,
  }) {
    return _dao.transaction(() async {
      await _dao.upsertOutboxMessage(groupMmsOutboxMessageToDrift(entry.retry()));
      final removed = await _attachmentsDao.replaceOutboxOfEntry(ConversationKindEnum.groupMms, entry.idKey, [
        for (final file in files) outboxAttachmentToDrift(ConversationKind.groupMms, entry.idKey, file),
      ]);
      if (madeAgain) await _attachmentsDao.remakeOutboxOfEntry(ConversationKindEnum.groupMms, entry.idKey);
      return [
        for (final file in entry.attachments)
          if (removed.contains(file.id)) file,
      ];
    });
  }

  /// The uploads of [entry] go again: the core no longer has them. Answers
  /// how many there were.
  Future<int> forgetOutboxMessageUploads(GroupMmsOutboxMessageEntry entry) {
    return _attachmentsDao.forgetUploadsOfEntry(ConversationKindEnum.groupMms, entry.idKey);
  }

  /// Writes the count of sends, the state and the failure code of [entry], if
  /// it is still in the outbox, as [SmsOutboxRepository.updateOutboxMessageSending].
  Future<int> updateOutboxMessageSending(GroupMmsOutboxMessageEntry entry) {
    return _dao.updateOutboxMessageSending(
      entry.idKey,
      entry.sendAttempts,
      ChatOutboxDataState.values.byName(entry.state.name),
      failureCode: entry.failureCode,
    );
  }

  /// Every unsent message to the group of [phoneNumbers], or to the stored
  /// group [conversationId]: what a delete of the group must not leave behind.
  Future<void> deleteOutboxMessagesOfGroup(int? conversationId, List<String> phoneNumbers) async {
    final key = GroupMmsConversation.numbersKey(phoneNumbers);
    for (final entry in await getOutboxMessages()) {
      final ofGroup = entry.conversationId == conversationId && conversationId != null;
      if (ofGroup || GroupMmsConversation.numbersKey(entry.phoneNumbers) == key) {
        await deleteOutboxMessage(entry.idKey);
      }
    }
  }

  Future<List<GroupMmsOutboxReadCursorEntry>> getOutboxReadCursors() async {
    final rows = await _dao.getOutboxReadCursors();
    return rows.map(groupMmsOutboxReadCursorFromDrift).toList();
  }

  Future<void> upsertOutboxReadCursor(GroupMmsOutboxReadCursorEntry entry) {
    return _dao.upsertOutboxReadCursor(groupMmsOutboxReadCursorToDrift(entry));
  }

  Future<int> deleteOutboxReadCursor(int conversationId) => _dao.deleteOutboxReadCursor(conversationId);

  /// Counts a failed send of [entry], which [upsertOutboxReadCursor] would
  /// not: it moves a cursor only to a later time.
  Future<int> updateOutboxReadCursorAttempts(GroupMmsOutboxReadCursorEntry entry) {
    return _dao.updateOutboxReadCursorAttempts(entry.conversationId, entry.sendAttempts);
  }

  Future<void> wipeOutboxData() => _dao.wipeOutboxData();
}
