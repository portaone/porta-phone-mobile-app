import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

/// The deletes, leaves and clears of whole conversations - chats, SMS, group
/// MMS - queued until the core can be told, in one queue for every kind.
class ConversationOutboxRepository {
  ConversationOutboxRepository({required AppDatabase appDatabase}) : _appDatabase = appDatabase;

  final AppDatabase _appDatabase;
  ConversationOutboxDao get _dao => _appDatabase.conversationOutboxDao;

  /// Queues [action] on a conversation; it replaces one already queued on it.
  Future<void> enqueue(ConversationKind kind, int conversationId, ConversationOutboxActionType action) {
    return _dao.upsertAction(
      ConversationOutboxActionData(
        kind: ConversationKindEnum.values.byName(kind.name),
        conversationId: conversationId,
        action: ConversationOutboxActionEnum.values.byName(action.name),
        sendAttempts: 0,
      ),
    );
  }

  Future<List<ConversationOutboxAction>> getActions() async => (await _dao.getActions()).map(_fromData).toList();

  Stream<List<ConversationOutboxAction>> watchActions() =>
      _dao.watchActions().map((rows) => rows.map(_fromData).toList());

  /// Writes [action]'s count of sends, if it is still queued.
  Future<void> recordAttempt(ConversationOutboxAction action) {
    return _dao.updateActionAttempts(_kindToData(action.kind), action.conversationId, action.sendAttempts);
  }

  Future<void> remove(ConversationKind kind, int conversationId) =>
      _dao.deleteAction(_kindToData(kind), conversationId);

  /// Drops every queued action on conversations of [kind].
  Future<void> wipeKind(ConversationKind kind) => _dao.deleteActionsOfKind(_kindToData(kind));

  static ConversationOutboxAction _fromData(ConversationOutboxActionData data) => ConversationOutboxAction(
    kind: ConversationKind.values.byName(data.kind.name),
    conversationId: data.conversationId,
    action: ConversationOutboxActionType.values.byName(data.action.name),
    sendAttempts: data.sendAttempts,
  );

  static ConversationKindEnum _kindToData(ConversationKind kind) => ConversationKindEnum.values.byName(kind.name);
}
