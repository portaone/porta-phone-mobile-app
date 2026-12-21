import 'package:app_database/src/tables/group_mms_conversations_table.dart';
import 'package:app_database/src/tables/sms_message_sync_cursor_table.dart';
import 'package:drift/drift.dart';

@DataClassName('GroupMmsMessageSyncCursorData')
class GroupMmsMessageSyncCursorTable extends Table {
  @override
  String get tableName => 'group_mms_message_sync_cursors';

  @override
  Set<Column> get primaryKey => {conversationId, cursorType};

  IntColumn get conversationId => integer().references(GroupMmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  TextColumn get cursorType => textEnum<SmsSyncCursorTypeEnum>()();

  IntColumn get timestampUsec => integer()();
}
