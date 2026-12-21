import 'package:app_database/src/tables/sending_enums.dart';
import 'package:app_database/src/tables/sms_conversations_table.dart';
import 'package:drift/drift.dart';

/// A conversation's messages are read by time - its history, its newest
/// message for the list - and without this every such read scans the table.
@TableIndex(name: 'sms_messages_conversation_created', columns: {#conversationId, #createdAtRemoteUsec})
@DataClassName('SmsMessageData')
class SmsMessagesTable extends Table {
  @override
  String get tableName => 'sms_messages';

  @override
  Set<Column> get primaryKey => {id};

  IntColumn get id => integer()();

  TextColumn get idKey => text()();

  TextColumn get externalId => text().nullable()();

  IntColumn get conversationId => integer().references(SmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  TextColumn get fromPhoneNumber => text()();

  TextColumn get toPhoneNumber => text()();

  TextColumn get sendingStatus => textEnum<SendingStatusEnum>()();

  /// Why a failed message was not delivered; null when the core does not know.
  TextColumn get sendingFailure => textEnum<DeliveryFailureReasonEnum>().nullable()();

  TextColumn get content => text()();

  IntColumn get createdAtRemoteUsec => integer()();

  IntColumn get updatedAtRemoteUsec => integer()();

  IntColumn get deletedAtRemoteUsec => integer().nullable()();
}
