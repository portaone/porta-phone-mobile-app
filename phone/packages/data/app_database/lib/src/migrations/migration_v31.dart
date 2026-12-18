import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v31.dart' as v31;

class MigrationV31 extends Migration {
  const MigrationV31();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // The files of messages are two new tables, and no message waiting to be
    // sent has a file yet. A message stored before this version has no rows
    // in them, and the core sends a message again only when it changes; the
    // cursors are moved back at the end, so that it is asked again.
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

    // A message that came while the app did not yet know of files may carry
    // some on the core: sent by a newer app, or an incoming MMS. The sync asks
    // only for what changed after the "newest" cursor, which is past such a
    // message for good. Moving that cursor back to the conversation's oldest
    // stored message makes the next sync read the stored messages once more,
    // this time with their files. It costs one pass over the history the
    // device already holds, once, after the upgrade. A microsecond is taken
    // off because the core answers what changed strictly after the cursor.
    for (final (table, key) in const [
      ('chat_message_sync_cursors', 'chat_id'),
      ('sms_message_sync_cursors', 'conversation_id'),
      ('group_mms_message_sync_cursors', 'conversation_id'),
    ]) {
      await db.customStatement('''
        UPDATE $table
        SET timestamp_usec = (
          SELECT oldest.timestamp_usec - 1 FROM $table AS oldest
          WHERE oldest.$key = $table.$key AND oldest.cursor_type = 'oldest'
        )
        WHERE cursor_type = 'newest'
          AND EXISTS (
            SELECT 1 FROM $table AS oldest
            WHERE oldest.$key = $table.$key AND oldest.cursor_type = 'oldest'
              AND oldest.timestamp_usec <= $table.timestamp_usec
          )
      ''');
    }
  }
}
