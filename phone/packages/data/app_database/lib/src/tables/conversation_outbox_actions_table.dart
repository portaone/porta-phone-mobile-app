import 'package:drift/drift.dart';

/// Which kind of conversation an outbox action is for: which table its id is in.
enum ConversationKindEnum { chat, sms, groupMms }

/// What is done to a conversation as a whole: deleted, left (a group chat),
/// or cleared for the user (a group MMS, "Delete for me").
enum ConversationOutboxActionEnum { delete, leave, clear }

/// What the user did to whole conversations while the core could not be told
/// yet, for every kind of conversation in one table: one pending action per
/// conversation. The list hides a conversation with an action here; the
/// worker sends it when it can, and drops it, the conversation shown again, if
/// the core refuses.
///
/// No foreign key: the id is in one of three tables, by [kind]. Rows go when
/// sent, refused, or when their kind is wiped.
@DataClassName('ConversationOutboxActionData')
class ConversationOutboxActionsTable extends Table {
  @override
  String get tableName => 'conversation_outbox_actions';

  @override
  Set<Column> get primaryKey => {kind, conversationId};

  TextColumn get kind => textEnum<ConversationKindEnum>()();

  IntColumn get conversationId => integer()();

  TextColumn get action => textEnum<ConversationOutboxActionEnum>()();

  IntColumn get sendAttempts => integer().withDefault(const Constant(0))();
}
