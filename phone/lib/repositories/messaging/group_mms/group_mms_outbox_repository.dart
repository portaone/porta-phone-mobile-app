import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

/// Group messages and read cursors written while offline, until the outbox
/// worker sends them.
class GroupMmsOutboxRepository with GroupMmsOutboxDriftMapper {
  GroupMmsOutboxRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  GroupMmsDao get _dao => _appDatabase.groupMmsDao;

  Future<List<GroupMmsOutboxMessageEntry>> getOutboxMessages() async {
    final rows = await _dao.getOutboxMessages();
    return rows.map(groupMmsOutboxMessageFromDrift).toList();
  }

  Stream<List<GroupMmsOutboxMessageEntry>> watchOutboxMessages() {
    return _dao.watchOutboxMessages().map((rows) => rows.map(groupMmsOutboxMessageFromDrift).toList());
  }

  Future<int> upsertOutboxMessage(GroupMmsOutboxMessageEntry entry) {
    return _dao.upsertOutboxMessage(groupMmsOutboxMessageToDrift(entry));
  }

  Future<int> deleteOutboxMessage(String idKey) => _dao.deleteOutboxMessage(idKey);

  /// Sends a failed message again.
  Future<int> retryOutboxMessage(GroupMmsOutboxMessageEntry entry) => upsertOutboxMessage(entry.retry());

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
