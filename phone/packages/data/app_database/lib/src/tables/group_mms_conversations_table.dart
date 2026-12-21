import 'package:drift/drift.dart';

/// A group MMS conversation: one thread with several outside numbers, ours
/// among them. The numbers are the conversation - another set is another
/// conversation - so they are one column, and the set is found by equality.
@DataClassName('GroupMmsConversationData')
class GroupMmsConversationsTable extends Table {
  @override
  String get tableName => 'group_mms_conversations';

  @override
  Set<Column> get primaryKey => {id};

  IntColumn get id => integer()();

  /// Every participant's number in E.164, sorted and joined by commas, as the
  /// core sorts them; E.164 has no comma, so the join is reversible.
  TextColumn get phoneNumbers => text()();

  /// More recipients than the provider takes: the group can be read, not
  /// replied to. The core reports it on every read of the conversation.
  BoolColumn get readOnly => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAtRemote => dateTime()();

  DateTimeColumn get updatedAtRemote => dateTime()();
}
