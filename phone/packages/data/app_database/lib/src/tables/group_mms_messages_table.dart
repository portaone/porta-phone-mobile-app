import 'package:app_database/src/tables/group_mms_conversations_table.dart';
import 'package:app_database/src/tables/sms_messages_table.dart';
import 'package:drift/drift.dart';

/// A message of a group MMS conversation. The recipients are not stored: they
/// are the conversation's numbers but [fromPhoneNumber].
@TableIndex(name: 'group_mms_messages_conversation_created', columns: {#conversationId, #createdAtRemoteUsec})
@DataClassName('GroupMmsMessageData')
class GroupMmsMessagesTable extends Table {
  @override
  String get tableName => 'group_mms_messages';

  @override
  Set<Column> get primaryKey => {id};

  IntColumn get id => integer()();

  TextColumn get idKey => text().nullable()();

  TextColumn get externalId => text().nullable()();

  IntColumn get conversationId => integer().references(GroupMmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  TextColumn get fromPhoneNumber => text()();

  /// One status per message, as for SMS: the core folds the recipients' into it.
  TextColumn get sendingStatus => textEnum<SmsSendingStatusEnum>()();

  TextColumn get content => text()();

  IntColumn get createdAtRemoteUsec => integer()();

  IntColumn get updatedAtRemoteUsec => integer()();

  IntColumn get deletedAtRemoteUsec => integer().nullable()();
}
