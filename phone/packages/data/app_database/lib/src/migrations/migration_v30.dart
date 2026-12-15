import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v30.dart' as v30;

class MigrationV30 extends Migration {
  const MigrationV30();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // Group MMS conversations are new tables; nothing is backfilled - the sync
    // worker fills them on its first run. Of the existing tables the SMS and
    // chat messages and chat members gain indexes, and the SMS outbox a state,
    // as the chat outbox did in v29.
    await m.createTable(v30.GroupMmsConversations(db));
    await m.createTable(v30.GroupMmsConversationUserSettings(db));
    await m.createTable(v30.GroupMmsMessages(db));
    await m.createTable(v30.GroupMmsMessageSyncCursors(db));
    await m.createTable(v30.GroupMmsMessageReadCursors(db));
    await m.createTable(v30.GroupMmsOutboxMessages(db));
    await m.createTable(v30.GroupMmsOutboxReadCursors(db));
    // Deletes, leaves and clears of whole conversations, of every kind,
    // queued until the core can be told.
    await m.createTable(v30.ConversationOutboxActions(db));

    // Every SMS entry an install holds is still being sent - the worker
    // deleted the ones it gave up on - so the default, pending, is the truth
    // for all of them. One already there gets no time and, being pending, is
    // drawn after the stored messages as before.
    final smsMessages = v30.SmsOutboxMessages(db);
    final smsDeletes = v30.SmsOutboxMessageDeletes(db);
    await m.addColumn(smsMessages, smsMessages.state);
    await m.addColumn(smsMessages, smsMessages.createdAt);
    await m.addColumn(smsDeletes, smsDeletes.state);

    // Why the core says a stored SMS was not delivered.
    final smsStored = v30.SmsMessages(db);
    await m.addColumn(smsStored, smsStored.sendingFailure);

    // Why a failed message failed, the core's code of its refusal, kept with
    // the entry for every kind; group messages have it from their table.
    await m.addColumn(smsMessages, smsMessages.failureCode);
    final chatMessages = v30.ChatOutboxMessages(db);
    await m.addColumn(chatMessages, chatMessages.failureCode);

    // A stored notification now says which kind of conversation it is of: a
    // chat, an SMS conversation and a group can share an id. The rows only let
    // the app take back a notification it showed, and the kind of an old one
    // cannot be told, so they go; such a notification stays on screen until
    // the user clears it.
    await m.deleteTable('active_messaging_notifications');
    await m.createTable(v30.ActiveMessagingNotifications(db));

    // A conversation's messages are read by time: its history, and its newest
    // message for the list, which watches it on every write. Without these each
    // read scans the whole table. The statements are those of schema_v30.dart,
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
    await m.createIndex(
      Index(
        'group_mms_messages_conversation_created',
        'CREATE INDEX group_mms_messages_conversation_created '
            'ON group_mms_messages (conversation_id, created_at_remote_usec)',
      ),
    );
  }
}
