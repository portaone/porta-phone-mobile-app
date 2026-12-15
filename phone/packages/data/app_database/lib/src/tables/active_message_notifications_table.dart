import 'package:drift/drift.dart';

import 'conversation_outbox_actions_table.dart';

@DataClassName('ActiveMessageNotificationData')
class ActiveMessageNotificationsTable extends Table {
  @override
  String get tableName => 'active_messaging_notifications';

  @override
  Set<Column> get primaryKey => {notificationId};

  TextColumn get notificationId => text()();

  /// The kind of conversation the ids below belong to: a chat, an SMS
  /// conversation and a group can share an id.
  TextColumn get kind => textEnum<ConversationKindEnum>()();

  IntColumn get messageId => integer()();

  IntColumn get conversationId => integer()();

  TextColumn get title => text()();

  TextColumn get body => text()();

  DateTimeColumn get time => dateTime()();
}
