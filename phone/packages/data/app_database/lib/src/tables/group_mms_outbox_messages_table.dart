import 'package:app_database/src/tables/chat_outbox_message_table.dart';
import 'package:app_database/src/tables/group_mms_conversations_table.dart';
import 'package:drift/drift.dart';

/// A group message written and not sent yet. Without a [conversationId] it is
/// the first message to a new set of numbers, which is sent on the user topic
/// with [toPhoneNumbers] and answered with the conversation the core found or made.
@DataClassName('GroupMmsOutboxMessageData')
class GroupMmsOutboxMessagesTable extends Table {
  @override
  String get tableName => 'group_mms_outbox_messages';

  @override
  Set<Column> get primaryKey => {idKey};

  TextColumn get idKey => text()();

  /// Set null, not cascaded, when the group goes: a group deleted on another
  /// device is dropped on the next sync, and a reply written to it meanwhile
  /// must stay - sent by its numbers, it finds or makes the group again.
  IntColumn get conversationId =>
      integer().nullable().references(GroupMmsConversationsTable, #id, onDelete: KeyAction.setNull)();

  TextColumn get fromPhoneNumber => text()();

  /// The recipients in E.164, sorted and joined by commas.
  TextColumn get toPhoneNumbers => text()();

  TextColumn get content => text()();

  IntColumn get sendAttempts => integer().withDefault(const Constant(0))();

  /// Failed is a message the core refused or the outbox gave up on, kept for
  /// the user to send again or discard, as for chats.
  TextColumn get state => textEnum<ChatOutboxDataState>().withDefault(Constant(ChatOutboxDataState.pending.name))();

  /// The core's code of the refusal of a failed message, which says why; null
  /// for one the outbox gave up on after its attempts.
  TextColumn get failureCode => text().nullable()();

  /// When the user sent the message, by the device's clock: a failed one stays
  /// in the conversation at this time.
  DateTimeColumn get createdAt => dateTime().nullable()();
}
