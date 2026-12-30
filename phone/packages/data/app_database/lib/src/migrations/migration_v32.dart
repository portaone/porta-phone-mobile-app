import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v32.dart' as v32;

class MigrationV32 extends Migration {
  const MigrationV32();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // Group MMS conversations are new tables; nothing is backfilled - the sync
    // worker fills them on its first run.
    await m.createTable(v32.GroupMmsConversations(db));
    await m.createTable(v32.GroupMmsConversationUserSettings(db));
    await m.createTable(v32.GroupMmsMessages(db));
    await m.createTable(v32.GroupMmsMessageSyncCursors(db));
    await m.createTable(v32.GroupMmsMessageReadCursors(db));
    await m.createTable(v32.GroupMmsOutboxMessages(db));
    await m.createTable(v32.GroupMmsOutboxReadCursors(db));

    // Why the core says a stored SMS was not delivered.
    final smsStored = v32.SmsMessages(db);
    await m.addColumn(smsStored, smsStored.sendingFailure);

    // A group's messages are read by time, as those of an SMS conversation
    // are. The statement is that of schema_v32.dart, which keeps its indexes on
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
