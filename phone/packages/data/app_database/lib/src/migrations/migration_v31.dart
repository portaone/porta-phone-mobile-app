import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v31.dart' as v31;

class MigrationV31 extends Migration {
  const MigrationV31();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // Deletes and leaves of whole conversations, of every kind, queued until
    // the core can be told.
    await m.createTable(v31.ConversationOutboxActions(db));

    // Every SMS entry an install holds is still being sent - the worker
    // deleted the ones it gave up on - so the default, pending, is the truth
    // for all of them. One already there gets no time and, being pending, is
    // drawn after the stored messages as before.
    final smsMessages = v31.SmsOutboxMessages(db);
    final smsDeletes = v31.SmsOutboxMessageDeletes(db);
    await m.addColumn(smsMessages, smsMessages.state);
    await m.addColumn(smsMessages, smsMessages.createdAt);
    await m.addColumn(smsDeletes, smsDeletes.state);

    // Why a failed message failed, the core's code of its refusal, kept with
    // the entry of chats and SMS alike.
    await m.addColumn(smsMessages, smsMessages.failureCode);
    final chatMessages = v31.ChatOutboxMessages(db);
    await m.addColumn(chatMessages, chatMessages.failureCode);

    // A conversation's messages are read by time: its history, and its newest
    // message for the list, which watches it on every write. Without these each
    // read scans the whole table. The statements are those of schema_v31.dart,
    // which keeps its indexes on the database class rather than as values a
    // migration can take.
    await m.createIndex(
      Index(
        'sms_messages_conversation_created',
        'CREATE INDEX sms_messages_conversation_created ON sms_messages (conversation_id, created_at_remote_usec)',
      ),
    );
    await m.createIndex(
      Index(
        'chat_messages_chat_created',
        'CREATE INDEX chat_messages_chat_created ON chat_messages (chat_id, created_at_remote_usec)',
      ),
    );
    await m.createIndex(Index('chat_members_chat', 'CREATE INDEX chat_members_chat ON chat_members (chat_id)'));
  }
}
