import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v33.dart' as v33;

class MigrationV33 extends Migration {
  const MigrationV33();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // Group MMS conversations are new tables; nothing is backfilled - the sync
    // worker fills them on its first run.
    await m.createTable(v33.GroupMmsConversations(db));
    await m.createTable(v33.GroupMmsConversationUserSettings(db));
    await m.createTable(v33.GroupMmsMessages(db));
    await m.createTable(v33.GroupMmsMessageSyncCursors(db));
    await m.createTable(v33.GroupMmsMessageReadCursors(db));
    await m.createTable(v33.GroupMmsOutboxMessages(db));
    await m.createTable(v33.GroupMmsOutboxReadCursors(db));

    // Why the core says a stored SMS was not delivered.
    final smsStored = v33.SmsMessages(db);
    await m.addColumn(smsStored, smsStored.sendingFailure);

    // A group's messages are read by time, as those of an SMS conversation
    // are. The statement is that of schema_v33.dart, which keeps its indexes on
    // the database class rather than as values a migration can take.
    await m.createIndex(
      Index(
        'group_mms_messages_conversation_created',
        'CREATE INDEX group_mms_messages_conversation_created '
            'ON group_mms_messages (conversation_id, created_at_remote_usec)',
      ),
    );
  }
}
