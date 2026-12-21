import 'package:app_database/src/tables/group_mms_conversations_table.dart';
import 'package:drift/drift.dart';

/// What the current user holds about one group MMS conversation, kept off the
/// conversation row as the SMS user settings are: several of our users can
/// hold numbers of one group, and the row is written whole on every sync.
@DataClassName('GroupMmsConversationUserSettingsData')
class GroupMmsConversationUserSettingsTable extends Table {
  @override
  String get tableName => 'group_mms_conversation_user_settings';

  @override
  Set<Column> get primaryKey => {conversationId};

  IntColumn get conversationId => integer().references(GroupMmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  /// Whether the user muted this conversation's notifications.
  BoolColumn get muted => boolean().withDefault(const Constant(false))();

  /// When the mute lapses, or null when it was set to last forever.
  IntColumn get mutedUntilUsec => integer().nullable()();

  /// The user's "delete": history up to this moment is hidden for them only,
  /// and the conversation shows again once a newer message arrives.
  IntColumn get clearedBeforeUsec => integer().nullable()();
}
