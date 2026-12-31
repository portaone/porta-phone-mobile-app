import 'package:app_database/src/tables/group_mms_conversations_table.dart';
import 'package:drift/drift.dart';

@DataClassName('GroupMmsOutboxReadCursorData')
class GroupMmsOutboxReadCursorsTable extends Table {
  @override
  String get tableName => 'group_mms_outbox_read_cursors';

  @override
  Set<Column> get primaryKey => {conversationId};

  IntColumn get conversationId => integer().references(GroupMmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  IntColumn get timestampUsec => integer()();

  IntColumn get sendAttempts => integer().withDefault(const Constant(0))();
}
