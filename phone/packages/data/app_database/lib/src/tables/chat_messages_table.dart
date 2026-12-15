import 'package:app_database/src/tables/chats_table.dart';
import 'package:drift/drift.dart';

/// A chat's messages are read by time - its history, its newest message for
/// the list - and without this every such read scans the table.
@TableIndex(name: 'chat_messages_chat_created', columns: {#chatId, #createdAtRemoteUsec})
@DataClassName('ChatMessageData')
class ChatMessagesTable extends Table {
  @override
  String get tableName => 'chat_messages';

  @override
  Set<Column> get primaryKey => {id};

  IntColumn get id => integer()();

  TextColumn get idKey => text()();

  TextColumn get senderId => text()();

  IntColumn get chatId => integer().references(ChatsTable, #id, onDelete: KeyAction.cascade)();

  IntColumn get replyToId => integer().nullable()();

  IntColumn get forwardFromId => integer().nullable()();

  TextColumn get authorId => text().nullable()();

  TextColumn get content => text()();

  IntColumn get createdAtRemoteUsec => integer()();

  IntColumn get updatedAtRemoteUsec => integer()();

  IntColumn get editedAtRemoteUsec => integer().nullable()();

  IntColumn get deletedAtRemoteUsec => integer().nullable()();
}
