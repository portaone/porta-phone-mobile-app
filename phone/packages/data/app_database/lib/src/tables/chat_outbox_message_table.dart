import 'package:app_database/src/tables/chats_table.dart';
import 'package:drift/drift.dart';

/// Where an outbox entry of a chat stands.
///
/// [failed] is kept apart from [pending] so the worker can stop sending an
/// entry without losing it: the user still sees it and chooses to send it
/// again or to throw it away. Shared by the message, edit and delete outboxes.
enum ChatOutboxDataState { pending, failed }

@DataClassName('ChatOutboxMessageData')
class ChatOutboxMessageTable extends Table {
  @override
  String get tableName => 'chat_outbox_messages';

  @override
  Set<Column> get primaryKey => {idKey};

  TextColumn get idKey => text()();

  IntColumn get chatId => integer().nullable().references(ChatsTable, #id, onDelete: KeyAction.cascade)();

  TextColumn get participantId => text().nullable()();

  IntColumn get replyToId => integer().nullable()();

  IntColumn get forwardFromId => integer().nullable()();

  TextColumn get authorId => text().nullable()();

  TextColumn get content => text()();

  IntColumn get sendAttempts => integer().withDefault(const Constant(0))();

  TextColumn get state => textEnum<ChatOutboxDataState>().withDefault(Constant(ChatOutboxDataState.pending.name))();

  /// The core's code of the refusal of a failed message, which says why; null
  /// for one the outbox gave up on after its attempts.
  TextColumn get failureCode => text().nullable()();

  /// When the user sent the message, by the device's clock.
  DateTimeColumn get createdAt => dateTime().nullable()();
}
