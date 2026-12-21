import 'package:app_database/src/app_database.dart';
import 'package:drift/drift.dart';

part 'active_message_notifications_dao.g.dart';

@DriftAccessor(tables: [ActiveMessageNotificationsTable])
class ActiveMessageNotificationsDao extends DatabaseAccessor<AppDatabase> with _$ActiveMessageNotificationsDaoMixin {
  ActiveMessageNotificationsDao(super.db);

  Future<List<ActiveMessageNotificationData>> getAllByConversation(ConversationKindEnum kind, int conversationId) {
    return (select(
      activeMessageNotificationsTable,
    )..where((t) => t.kind.equalsValue(kind) & t.conversationId.equals(conversationId))).get();
  }

  Future<int> set(ActiveMessageNotificationData notification) {
    return into(activeMessageNotificationsTable).insertOnConflictUpdate(notification);
  }

  Future<int> deleteByNotification(String notificationId) {
    return (delete(activeMessageNotificationsTable)..where((t) => t.notificationId.equals(notificationId))).go();
  }

  Future<int> deleteByConversation(ConversationKindEnum kind, int conversationId) {
    return (delete(
      activeMessageNotificationsTable,
    )..where((t) => t.kind.equalsValue(kind) & t.conversationId.equals(conversationId))).go();
  }

  Future<int> deleteByMessage(ConversationKindEnum kind, int messageId) {
    return (delete(
      activeMessageNotificationsTable,
    )..where((t) => t.kind.equalsValue(kind) & t.messageId.equals(messageId))).go();
  }

  Future wipeData() async {
    await delete(activeMessageNotificationsTable).go();
  }
}
