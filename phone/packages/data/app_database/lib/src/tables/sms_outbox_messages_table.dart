import 'package:app_database/src/tables/chat_outbox_message_table.dart';
import 'package:app_database/src/tables/sms_conversations_table.dart';
import 'package:drift/drift.dart';

@DataClassName('SmsOutboxMessageData')
class SmsOutboxMessagesTable extends Table {
  @override
  String get tableName => 'sms_outbox_messages';

  @override
  Set<Column> get primaryKey => {idKey};

  TextColumn get idKey => text()();

  IntColumn get conversationId =>
      integer().nullable().references(SmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  TextColumn get fromPhoneNumber => text()();

  TextColumn get toPhoneNumber => text()();

  TextColumn get recepientId => text().nullable()();

  TextColumn get content => text()();

  IntColumn get sendAttempts => integer().withDefault(const Constant(0))();

  /// Pending while the worker sends it; failed once it gave up, until the user
  /// sends it again or throws it away.
  TextColumn get state => textEnum<ChatOutboxDataState>().withDefault(Constant(ChatOutboxDataState.pending.name))();

  /// The core's code of the refusal of a failed message, which says why; null
  /// for one the outbox gave up on after its attempts.
  TextColumn get failureCode => text().nullable()();

  /// When the user sent the message, by the device's clock.
  DateTimeColumn get createdAt => dateTime().nullable()();
}
