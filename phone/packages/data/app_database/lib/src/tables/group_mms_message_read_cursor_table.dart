import 'package:app_database/src/tables/group_mms_conversations_table.dart';
import 'package:drift/drift.dart';

/// Every reader's cursor of a group, ours among them.
@DataClassName('GroupMmsMessageReadCursorData')
class GroupMmsMessageReadCursorTable extends Table {
  @override
  String get tableName => 'group_mms_message_read_cursors';

  @override
  Set<Column> get primaryKey => {conversationId, tenantId, userId};

  IntColumn get conversationId => integer().references(GroupMmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  /// A user is a user id within a tenant: two tenants can hold the same id.
  TextColumn get tenantId => text()();

  TextColumn get userId => text()();

  IntColumn get timestampUsec => integer()();
}
