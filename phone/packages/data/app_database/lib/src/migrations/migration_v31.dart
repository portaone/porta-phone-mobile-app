import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v31.dart' as v31;

class MigrationV31 extends Migration {
  const MigrationV31();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // The files of messages are two new tables and nothing is backfilled: a
    // stored message gets its attachments the next time the core sends it,
    // and no message waiting to be sent has a file yet.
    await m.createTable(v31.MessageAttachments(db));
    await m.createTable(v31.OutboxAttachments(db));

    // The attachments of a page of messages are read by the keys of its
    // messages, and the files of an outbox entry by its key. The statements
    // are those of schema_v31.dart, which keeps its indexes on the database
    // class rather than as values a migration can take.
    for (final (table, column) in const [
      ('message_attachments', 'chat_message'),
      ('message_attachments', 'sms_message'),
      ('message_attachments', 'group_mms_message'),
    ]) {
      await m.createIndex(Index('${table}_$column', 'CREATE INDEX ${table}_$column ON $table (${column}_id)'));
    }
    for (final (table, column) in const [
      ('outbox_attachments', 'chat_outbox'),
      ('outbox_attachments', 'sms_outbox'),
      ('outbox_attachments', 'group_mms_outbox'),
    ]) {
      await m.createIndex(Index('${table}_$column', 'CREATE INDEX ${table}_$column ON $table (${column}_id_key)'));
    }
  }
}
