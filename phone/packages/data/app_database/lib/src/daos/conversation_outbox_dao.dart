import 'package:app_database/src/app_database.dart';
import 'package:drift/drift.dart';

part 'conversation_outbox_dao.g.dart';

@DriftAccessor(tables: [ConversationOutboxActionsTable])
class ConversationOutboxDao extends DatabaseAccessor<AppDatabase> with _$ConversationOutboxDaoMixin {
  ConversationOutboxDao(super.db);

  Future<List<ConversationOutboxActionData>> getActions() => select(conversationOutboxActionsTable).get();

  Stream<List<ConversationOutboxActionData>> watchActions() => select(conversationOutboxActionsTable).watch();

  /// Queues [action]; a later one for the same conversation replaces it.
  Future<int> upsertAction(Insertable<ConversationOutboxActionData> action) {
    return into(conversationOutboxActionsTable).insertOnConflictUpdate(action);
  }

  /// Writes the count of sends of the action on the conversation, if it is
  /// still queued: one removed meanwhile stays removed.
  Future<int> updateActionAttempts(ConversationKindEnum kind, int conversationId, int sendAttempts) {
    return (update(conversationOutboxActionsTable)
          ..where((t) => t.kind.equalsValue(kind) & t.conversationId.equals(conversationId)))
        .write(ConversationOutboxActionDataCompanion(sendAttempts: Value(sendAttempts)));
  }

  Future<int> deleteAction(ConversationKindEnum kind, int conversationId) {
    return (delete(
      conversationOutboxActionsTable,
    )..where((t) => t.kind.equalsValue(kind) & t.conversationId.equals(conversationId))).go();
  }

  /// Drops every action on conversations of [kind].
  Future<int> deleteActionsOfKind(ConversationKindEnum kind) {
    return (delete(conversationOutboxActionsTable)..where((t) => t.kind.equalsValue(kind))).go();
  }
}
