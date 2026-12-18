import 'package:test/test.dart';

import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';

import 'package:app_database/app_database.dart';
import 'package:app_database/src/migrations/migrations.dart';

// Import the generated schema helper to instantiate databases at old versions.
import 'package:app_database/src/migrations/generated/schema.dart';
import 'package:app_database/src/migrations/generated/schema_v18.dart' as v18;
import 'package:app_database/src/migrations/generated/schema_v19.dart' as v19;
import 'package:app_database/src/migrations/generated/schema_v20.dart' as v20;
import 'package:app_database/src/migrations/generated/schema_v22.dart' as v22;
import 'package:app_database/src/migrations/generated/schema_v23.dart' as v23;
import 'package:app_database/src/migrations/generated/schema_v24.dart' as v24;
import 'package:app_database/src/migrations/generated/schema_v25.dart' as v25;
import 'package:app_database/src/migrations/generated/schema_v26.dart' as v26;
import 'package:app_database/src/migrations/generated/schema_v27.dart' as v27;
import 'package:app_database/src/migrations/generated/schema_v28.dart' as v28;
import 'package:app_database/src/migrations/generated/schema_v29.dart' as v29;
import 'package:app_database/src/migrations/generated/schema_v30.dart' as v30;
import 'package:app_database/src/migrations/generated/schema_v31.dart' as v31;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  // Test all possible schema migrations with a simple test that just ensures
  // the schema is correct after the migration.
  // More complex tests ensuring data integrity are written below.
  group('general migration', () {
    final currentSchema = migrations.schemaVersion;

    for (var oldVersion = 1; oldVersion < currentSchema; oldVersion++) {
      group('from v$oldVersion', () {
        for (var targetVersion = oldVersion + 1; targetVersion <= currentSchema; targetVersion++) {
          test('to v$targetVersion', () async {
            final connection = await verifier.startAt(oldVersion);
            final appDatabase = AppDatabase(connection);
            try {
              await verifier.migrateAndValidate(appDatabase, targetVersion);
            } finally {
              await appDatabase.close();
            }
          });
        }
      });
    }
  });

  group('migration v19 data integrity', () {
    test('migrates old favorites and creates outbox entries', () async {
      final schema = await verifier.schemaAt(18);
      try {
        final oldDb = v18.DatabaseAtV18(schema.newConnection());

        await oldDb.customStatement(
          "INSERT INTO contacts (id, source_type, source_id, kind) VALUES (1, 0, 'device_source_1', 0)",
        );
        await oldDb.customStatement(
          "INSERT INTO contacts (id, source_type, source_id, kind) VALUES (2, 1, 'pbx_source_1', 0)",
        );

        await oldDb.customStatement(
          "INSERT INTO contact_phones (id, number, label, contact_id) VALUES (1, '1001', 'Mobile', 1)",
        );
        await oldDb.customStatement(
          "INSERT INTO contact_phones (id, number, label, contact_id) VALUES (2, '2001', 'Desk', 2)",
        );

        await oldDb.customStatement('INSERT INTO favorites (id, contact_phone_id, position) VALUES (1, 1, 0)');
        await oldDb.customStatement('INSERT INTO favorites (id, contact_phone_id, position) VALUES (2, 2, 1)');
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 19);
        await appDatabase.close();

        final checkDb = v19.DatabaseAtV19(schema.newConnection());

        final favoritesV2Rows = await checkDb.customSelect('''
          SELECT number, source_type, source_id, label, position
          FROM favorites_v2
          ORDER BY position ASC
          ''').get();

        expect(favoritesV2Rows.length, 2);
        expect(favoritesV2Rows[0].read<String>('number'), '1001');
        expect(favoritesV2Rows[0].read<String>('source_type'), 'device');
        expect(favoritesV2Rows[0].read<String>('source_id'), 'device_source_1');
        expect(favoritesV2Rows[0].read<String>('label'), 'Mobile');
        expect(favoritesV2Rows[0].read<int>('position'), 0);

        expect(favoritesV2Rows[1].read<String>('number'), '2001');
        expect(favoritesV2Rows[1].read<String>('source_type'), 'pbx');
        expect(favoritesV2Rows[1].read<String>('source_id'), 'pbx_source_1');
        expect(favoritesV2Rows[1].read<String>('label'), 'Desk');
        expect(favoritesV2Rows[1].read<int>('position'), 1);

        final outboxRows = await checkDb.customSelect('''
          SELECT number, source_type, action, source_id, label, position, send_attempts, timestamp_usec
          FROM favorites_outbox
          ORDER BY position ASC
          ''').get();

        expect(outboxRows.length, 2);

        expect(outboxRows[0].read<String>('number'), '1001');
        expect(outboxRows[0].read<String>('source_type'), 'device');
        expect(outboxRows[0].read<String>('action'), 'upsert');
        expect(outboxRows[0].read<String>('source_id'), 'device_source_1');
        expect(outboxRows[0].read<String>('label'), 'Mobile');
        expect(outboxRows[0].read<int>('position'), 0);
        expect(outboxRows[0].read<int>('send_attempts'), 0);
        expect(outboxRows[0].read<int>('timestamp_usec') > 0, isTrue);

        expect(outboxRows[1].read<String>('number'), '2001');
        expect(outboxRows[1].read<String>('source_type'), 'pbx');
        expect(outboxRows[1].read<String>('action'), 'upsert');
        expect(outboxRows[1].read<String>('source_id'), 'pbx_source_1');
        expect(outboxRows[1].read<String>('label'), 'Desk');
        expect(outboxRows[1].read<int>('position'), 1);
        expect(outboxRows[1].read<int>('send_attempts'), 0);
        expect(outboxRows[1].read<int>('timestamp_usec') > 0, isTrue);
        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });

  group('migration v20 data integrity', () {
    test('preserves existing contact_phones rows after constraint change', () async {
      final schema = await verifier.schemaAt(19);
      try {
        final oldDb = v19.DatabaseAtV19(schema.newConnection());

        await oldDb.customStatement(
          "INSERT INTO contacts (id, source_type, source_id, kind) VALUES (1, 1, 'ext_source_1', 0)",
        );

        // Insert two phone rows with different numbers (valid in v19: UNIQUE(number, contact_id))
        await oldDb.customStatement(
          "INSERT INTO contact_phones (id, number, label, contact_id) VALUES (1, '16042000001', 'number', 1)",
        );
        await oldDb.customStatement(
          "INSERT INTO contact_phones (id, number, label, contact_id) VALUES (2, '1601', 'ext', 1)",
        );

        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 20);
        await appDatabase.close();

        final checkDb = v20.DatabaseAtV20(schema.newConnection());

        final rows = await checkDb
            .customSelect('SELECT number, label FROM contact_phones WHERE contact_id = 1 ORDER BY id ASC')
            .get();

        expect(rows.length, 2);
        expect(rows[0].read<String>('number'), '16042000001');
        expect(rows[0].read<String>('label'), 'number');
        expect(rows[1].read<String>('number'), '1601');
        expect(rows[1].read<String>('label'), 'ext');

        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('favorites FK to contact_phones remains valid after migration', () async {
      final schema = await verifier.schemaAt(19);
      try {
        final oldDb = v19.DatabaseAtV19(schema.newConnection());

        await oldDb.customStatement(
          "INSERT INTO contacts (id, source_type, source_id, kind) VALUES (1, 1, 'ext_source_1', 0)",
        );
        await oldDb.customStatement(
          "INSERT INTO contact_phones (id, number, label, contact_id) VALUES (1, '16042000001', 'number', 1)",
        );
        await oldDb.customStatement('INSERT INTO favorites (id, contact_phone_id, position) VALUES (1, 1, 0)');
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 20);
        await appDatabase.close();

        final checkDb = v20.DatabaseAtV20(schema.newConnection());

        await checkDb.customStatement('PRAGMA foreign_keys = ON');

        // PRAGMA foreign_key_check returns rows only for violations; empty means all FKs are valid.
        final violations = await checkDb.customSelect('PRAGMA foreign_key_check(favorites)').get();
        expect(violations, isEmpty);

        final favoriteRows = await checkDb.customSelect('SELECT id, contact_phone_id FROM favorites').get();
        expect(favoriteRows.length, 1);
        expect(favoriteRows[0].read<int>('contact_phone_id'), 1);

        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('new schema allows same number with different labels for same contact', () async {
      final schema = await verifier.schemaAt(19);
      try {
        final oldDb = v19.DatabaseAtV19(schema.newConnection());

        await oldDb.customStatement(
          "INSERT INTO contacts (id, source_type, source_id, kind) VALUES (1, 1, 'ext_source_1', 0)",
        );
        await oldDb.customStatement(
          "INSERT INTO contact_phones (id, number, label, contact_id) VALUES (1, '16042000002', 'number', 1)",
        );
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 20);
        await appDatabase.close();

        final checkDb = v20.DatabaseAtV20(schema.newConnection());

        // In v20, same number with different label is allowed (UNIQUE(number, label, contact_id))
        await checkDb.customStatement(
          "INSERT INTO contact_phones (id, number, label, contact_id) VALUES (2, '16042000002', 'sms', 1)",
        );

        final rows = await checkDb
            .customSelect('SELECT number, label FROM contact_phones WHERE contact_id = 1 ORDER BY id ASC')
            .get();

        expect(rows.length, 2);
        expect(rows.any((r) => r.read<String>('label') == 'number'), isTrue);
        expect(rows.any((r) => r.read<String>('label') == 'sms'), isTrue);

        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });

  group('migration v23 data integrity', () {
    test('preserves existing cdrs rows after dropping the redundant UNIQUE', () async {
      final schema = await verifier.schemaAt(22);
      try {
        final oldDb = v22.DatabaseAtV22(schema.newConnection());

        await oldDb.customStatement('''
          INSERT INTO cdrs (
            call_id, direction, status, callee, callee_number, caller, caller_number,
            connect_time_usec, disconnect_time_usec, disconnect_reason, duration_seconds, recording_id
          ) VALUES ('call-1', 'incoming', 'accepted', 'Alice', '1001', 'Bob', '2001', 100, 200, 'normal', 60, 'rec-1')
        ''');
        await oldDb.customStatement('''
          INSERT INTO cdrs (
            call_id, direction, status, callee, caller,
            connect_time_usec, disconnect_time_usec, disconnect_reason, duration_seconds
          ) VALUES ('call-2', 'outgoing', 'missed', 'Carol', 'Dave', 300, 400, 'busy', 0)
        ''');
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 23);
        await appDatabase.close();

        final checkDb = v23.DatabaseAtV23(schema.newConnection());

        final rows = await checkDb
            .customSelect('SELECT call_id, status, duration_seconds, recording_id FROM cdrs ORDER BY call_id ASC')
            .get();

        expect(rows.length, 2);
        expect(rows[0].read<String>('call_id'), 'call-1');
        expect(rows[0].read<String>('status'), 'accepted');
        expect(rows[0].read<int>('duration_seconds'), 60);
        expect(rows[0].read<String>('recording_id'), 'rec-1');
        expect(rows[1].read<String>('call_id'), 'call-2');
        expect(rows[1].read<String?>('recording_id'), null);

        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('primary key still rejects duplicate call_id after migration', () async {
      final schema = await verifier.schemaAt(22);
      try {
        final oldDb = v22.DatabaseAtV22(schema.newConnection());
        await oldDb.customStatement('''
          INSERT INTO cdrs (
            call_id, direction, status, callee, caller,
            connect_time_usec, disconnect_time_usec, disconnect_reason, duration_seconds
          ) VALUES ('call-1', 'incoming', 'accepted', 'Alice', 'Bob', 100, 200, 'normal', 60)
        ''');
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 23);
        await appDatabase.close();

        final checkDb = v23.DatabaseAtV23(schema.newConnection());

        await expectLater(
          checkDb.customStatement('''
            INSERT INTO cdrs (
              call_id, direction, status, callee, caller,
              connect_time_usec, disconnect_time_usec, disconnect_reason, duration_seconds
            ) VALUES ('call-1', 'outgoing', 'declined', 'X', 'Y', 1, 2, 'normal', 1)
          '''),
          throwsA(anything),
        );

        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });

  group('migration v24 data integrity', () {
    test('preserves dialog_info rows and adds a nullable has_video column', () async {
      final schema = await verifier.schemaAt(23);
      try {
        final oldDb = v23.DatabaseAtV23(schema.newConnection());
        await oldDb.customStatement('''
          INSERT INTO dialog_info (
            id_key, entity_number, state, arrival_version, arrival_time_usec
          ) VALUES ('dlg-1', '111000333', 'confirmed', '1', 1000)
        ''');
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 24);
        await appDatabase.close();

        final checkDb = v24.DatabaseAtV24(schema.newConnection());
        final rows = await checkDb.customSelect('SELECT id_key, has_video FROM dialog_info').get();
        expect(rows, hasLength(1));
        expect(rows.single.read<String>('id_key'), 'dlg-1');
        // The new column exists and is null for rows migrated from v23.
        // (matcher's `isNull` clashes with drift's SQL `isNull`, so compare to the literal.)
        expect(rows.single.data['has_video'], null);

        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('has_video accepts null/0/1 and rejects other values after migration', () async {
      final schema = await verifier.schemaAt(23);
      try {
        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 24);
        await appDatabase.close();

        final checkDb = v24.DatabaseAtV24(schema.newConnection());

        // null and 0/1 are allowed by `NULL CHECK (has_video IN (0, 1))`.
        await checkDb.customStatement('''
          INSERT INTO dialog_info (id_key, entity_number, state, arrival_version, arrival_time_usec, has_video)
          VALUES ('dlg-null', '1', 'confirmed', '1', 1, NULL)
        ''');
        await checkDb.customStatement('''
          INSERT INTO dialog_info (id_key, entity_number, state, arrival_version, arrival_time_usec, has_video)
          VALUES ('dlg-true', '1', 'confirmed', '1', 1, 1)
        ''');

        // Any other value violates the CHECK constraint.
        await expectLater(
          checkDb.customStatement('''
            INSERT INTO dialog_info (id_key, entity_number, state, arrival_version, arrival_time_usec, has_video)
            VALUES ('dlg-bad', '1', 'confirmed', '1', 1, 2)
          '''),
          throwsA(anything),
        );

        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });

  group('migration v25 data integrity', () {
    test('backfills the sync cursor from the newest record when CDRs exist', () async {
      final schema = await verifier.schemaAt(24);
      try {
        final oldDb = v24.DatabaseAtV24(schema.newConnection());
        await oldDb.customStatement('''
          INSERT INTO cdrs (call_id, direction, status, callee, callee_number, caller, caller_number,
            connect_time_usec, disconnect_time_usec, disconnect_reason, duration_seconds)
          VALUES ('call-1', 'incoming', 'accepted', '1000', '1000', '2000', '2000', 100, 200, 'normal', 10)
        ''');
        await oldDb.customStatement('''
          INSERT INTO cdrs (call_id, direction, status, callee, callee_number, caller, caller_number,
            connect_time_usec, disconnect_time_usec, disconnect_reason, duration_seconds)
          VALUES ('call-2', 'outgoing', 'accepted', '2000', '2000', '1000', '1000', 300, 400, 'normal', 10)
        ''');
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 25);
        await appDatabase.close();

        final checkDb = v25.DatabaseAtV25(schema.newConnection());
        final rows = await checkDb.customSelect('SELECT id, timestamp_usec FROM cdr_sync_cursors').get();
        expect(rows.length, 1);
        expect(rows.single.data['id'], 0);
        expect(rows.single.data['timestamp_usec'], 300);
        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('leaves no sync cursor when CDR history is empty', () async {
      final schema = await verifier.schemaAt(24);
      try {
        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 25);
        await appDatabase.close();

        final checkDb = v25.DatabaseAtV25(schema.newConnection());
        final rows = await checkDb.customSelect('SELECT id FROM cdr_sync_cursors').get();
        expect(rows, isEmpty);
        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });
  group('migration v29 data integrity', () {
    test('keeps the queued message, edit and delete, each pending', () async {
      final schema = await verifier.schemaAt(28);
      try {
        final oldDb = v28.DatabaseAtV28(schema.newConnection());
        await oldDb.customStatement("""
          INSERT INTO chats (id, type, name, created_at_remote, updated_at_remote)
          VALUES (7, 'direct', NULL, 1756684800, 1756684800)
        """);
        await oldDb.customStatement("""
          INSERT INTO chat_outbox_messages (id_key, chat_id, content, send_attempts)
          VALUES ('k1', 7, 'hello', 3)
        """);
        await oldDb.customStatement("""
          INSERT INTO chat_outbox_message_edits (id, id_key, chat_id, new_content, send_attempts)
          VALUES (501, 'sent-1', 7, 'new text', 1)
        """);
        await oldDb.customStatement("""
          INSERT INTO chat_outbox_message_deletes (id, id_key, chat_id, send_attempts)
          VALUES (502, 'sent-2', 7, 0)
        """);
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 29);
        await appDatabase.close();

        // Before this version a spent entry was deleted, so whatever is still
        // queued is being sent: none of it may come out of the upgrade failed.
        final checkDb = v29.DatabaseAtV29(schema.newConnection());
        final messages = await checkDb
            .customSelect('SELECT id_key, send_attempts, state, created_at FROM chat_outbox_messages')
            .get();
        expect(messages.single.read<String>('id_key'), 'k1');
        expect(messages.single.read<int>('send_attempts'), 3);
        expect(messages.single.read<String>('state'), 'pending');
        // No time is known for it; being pending, it is drawn as the newest anyway.
        expect(messages.single.read<int?>('created_at'), equals(null));
        final edits = await checkDb.customSelect('SELECT new_content, state FROM chat_outbox_message_edits').get();
        expect(edits.single.read<String>('new_content'), 'new text');
        expect(edits.single.read<String>('state'), 'pending');
        final deletes = await checkDb.customSelect('SELECT id, state FROM chat_outbox_message_deletes').get();
        expect(deletes.single.read<int>('id'), 502);
        expect(deletes.single.read<String>('state'), 'pending');
        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });
  group('migration v30 data integrity', () {
    test(
      'keeps stored SMS and queued SMS sends, pending, indexes the messages, adds empty group tables and drops kindless notifications',
      () async {
        final schema = await verifier.schemaAt(29);
        try {
          final oldDb = v29.DatabaseAtV29(schema.newConnection());
          await oldDb.customStatement("""
          INSERT INTO sms_conversations (id, first_phone_number, second_phone_number,
            created_at_remote, updated_at_remote)
          VALUES (7, '123010', '123009', 1756684800, 1756684800)
        """);
          await oldDb.customStatement("""
          INSERT INTO sms_messages (id, id_key, conversation_id, from_phone_number, to_phone_number,
            sending_status, content, created_at_remote_usec, updated_at_remote_usec)
          VALUES (1, 'k1', 7, '123009', '123010', 'delivered', 'hello', 100, 100)
        """);
          await oldDb.customStatement("""
          INSERT INTO sms_outbox_messages (id_key, conversation_id, from_phone_number, to_phone_number,
            content, send_attempts)
          VALUES ('out-1', 7, '123010', '123009', 'queued', 2)
        """);
          await oldDb.customStatement("""
          INSERT INTO sms_outbox_message_deletes (id, id_key, conversation_id, send_attempts)
          VALUES (1, 'k1', 7, 0)
        """);
          await oldDb.customStatement("""
          INSERT INTO active_messaging_notifications (notification_id, message_id, conversation_id, title, body, time)
          VALUES ('n1', 1, 7, 'Anna', 'hello', 1756684800)
        """);
          await oldDb.close();

          final appDatabase = AppDatabase(schema.newConnection());
          await verifier.migrateAndValidate(appDatabase, 30);
          await appDatabase.close();

          final checkDb = v30.DatabaseAtV30(schema.newConnection());

          final messages = await checkDb.customSelect('SELECT content, sending_failure FROM sms_messages').get();
          expect(messages.single.read<String>('content'), 'hello');
          expect(messages.single.read<String?>('sending_failure'), equals(null));

          final indexes = await checkDb
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE '%_conversation_created'",
              )
              .get();
          expect(indexes.map((row) => row.read<String>('name')), {
            'sms_messages_conversation_created',
            'group_mms_messages_conversation_created',
          });
          final chatIndexes = await checkDb
              .customSelect("SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'chat_%'")
              .get();
          expect(
            chatIndexes.map((row) => row.read<String>('name')),
            containsAll(['chat_messages_chat_created', 'chat_members_chat']),
          );

          // Before this version a spent SMS entry was deleted, so whatever is still
          // queued is being sent: none of it may come out of the upgrade failed.
          final queued = await checkDb
              .customSelect('SELECT send_attempts, state, created_at FROM sms_outbox_messages')
              .get();
          expect(queued.single.read<int>('send_attempts'), 2);
          expect(queued.single.read<String>('state'), 'pending');
          expect(queued.single.read<int?>('created_at'), equals(null));
          final deletes = await checkDb.customSelect('SELECT state FROM sms_outbox_message_deletes').get();
          expect(deletes.single.read<String>('state'), 'pending');
          final failureCodes = await checkDb.customSelect('SELECT failure_code FROM sms_outbox_messages').get();
          expect(failureCodes.single.read<String?>('failure_code'), equals(null));

          // A notification of before cannot say which kind of conversation it is of.
          expect(await checkDb.customSelect('SELECT * FROM active_messaging_notifications').get(), isEmpty);

          expect(await checkDb.customSelect('SELECT * FROM group_mms_conversations').get(), isEmpty);
          expect(await checkDb.customSelect('SELECT * FROM conversation_outbox_actions').get(), isEmpty);
          await checkDb.close();
        } finally {
          schema.close();
        }
      },
    );
  });

  group('migration v28 data integrity', () {
    test('keeps stored conversations and knows no mute until the next sync', () async {
      final schema = await verifier.schemaAt(27);
      try {
        final oldDb = v27.DatabaseAtV27(schema.newConnection());
        await oldDb.customStatement("""
          INSERT INTO chats (id, type, name, created_at_remote, updated_at_remote)
          VALUES (42, 'group', 'engineering', 1756684800, 1756684800)
        """);
        await oldDb.customStatement("""
          INSERT INTO sms_conversations (id, first_phone_number, second_phone_number,
            created_at_remote, updated_at_remote)
          VALUES (7, '123010', '123009', 1756684800, 1756684800)
        """);
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 28);
        await appDatabase.close();

        final checkDb = v28.DatabaseAtV28(schema.newConnection());

        final chats = await checkDb.customSelect('SELECT id, name FROM chats').get();
        expect(chats, hasLength(1));
        expect(chats.single.read<String>('name'), 'engineering');
        expect(await checkDb.customSelect('SELECT id FROM sms_conversations').get(), hasLength(1));

        // Nothing is backfilled. A mute is the core's to report and rides on
        // every chat:get, so an upgraded install learns what is muted on its
        // next sync; writing "not muted" rows here would claim knowledge this
        // client does not have.
        expect(await checkDb.customSelect('SELECT * FROM chat_user_settings').get(), isEmpty);
        expect(await checkDb.customSelect('SELECT * FROM sms_conversation_user_settings').get(), isEmpty);

        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('a mute cannot outlive the conversation it hangs off', () async {
      final schema = await verifier.schemaAt(28);
      try {
        final db = v28.DatabaseAtV28(schema.newConnection());
        await db.customStatement('PRAGMA foreign_keys = ON');
        await db.customStatement("""
          INSERT INTO chats (id, type, name, created_at_remote, updated_at_remote)
          VALUES (42, 'group', 'engineering', 1756684800, 1756684800)
        """);
        await db.customStatement('''
          INSERT INTO chat_user_settings (chat_id, muted, muted_until_usec)
          VALUES (42, 1, NULL)
        ''');

        await db.customStatement('DELETE FROM chats WHERE id = 42');

        expect(await db.customSelect('SELECT * FROM chat_user_settings').get(), isEmpty);
        await db.close();
      } finally {
        schema.close();
      }
    });
  });

  group('migration v27 data integrity', () {
    test('the stored cursor becomes the sync row and nothing claims a walk', () async {
      final schema = await verifier.schemaAt(26);
      try {
        final oldDb = v26.DatabaseAtV26(schema.newConnection());
        await oldDb.customStatement('''
          INSERT INTO cdrs (call_id, callee, callee_number, caller, caller_number, connect_time_usec,
                            disconnect_time_usec, disconnect_reason, duration_seconds, direction, status)
          VALUES ('cdr-1', '1000', '1000', '2000', '2000', 1758000000000000,
                  1758000060000000, 'normal', 60, 'incoming', 'accepted')
        ''');
        await oldDb.customStatement('INSERT INTO cdr_sync_cursors (id, timestamp_usec) VALUES (0, 1758000100000000)');
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 27);
        await appDatabase.close();

        final checkDb = v27.DatabaseAtV27(schema.newConnection());
        final cdrs = await checkDb.customSelect('SELECT call_id FROM cdrs').get();
        expect(cdrs.single.read<String>('call_id'), 'cdr-1');

        // The one row an old store held is the sync cursor, and it has to
        // survive AS that: its presence is what says a cycle completed.
        final rows = await checkDb.customSelect('SELECT kind, timestamp_usec FROM cdr_sync_cursors').get();
        expect(rows, hasLength(1), reason: 'no second row appears from nowhere');
        expect(rows.single.read<String>('kind'), 'sync');
        expect(rows.single.read<int>('timestamp_usec'), 1758000100000000);
        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('an empty table migrates to an empty one', () async {
      final schema = await verifier.schemaAt(26);
      try {
        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 27);
        await appDatabase.close();

        // A store that never completed a cycle must not come out of the
        // migration claiming it did.
        final checkDb = v27.DatabaseAtV27(schema.newConnection());
        final rows = await checkDb.customSelect('SELECT kind FROM cdr_sync_cursors').get();
        expect(rows, isEmpty);
        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });

  group('migration v26 data integrity', () {
    test('keeps stored voicemails and leaves both new flags null', () async {
      final schema = await verifier.schemaAt(25);
      try {
        final oldDb = v25.DatabaseAtV25(schema.newConnection());
        await oldDb.customStatement("""
          INSERT INTO voicemails (id, date, duration, sender, receiver, seen, size, type)
          VALUES ('vm-1', '2026-09-15T10:00:00Z', 3.45, '123010', '123009', 1, 5, 'voice')
        """);
        await oldDb.close();

        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 26);
        await appDatabase.close();

        final checkDb = v26.DatabaseAtV26(schema.newConnection());
        final rows = await checkDb.customSelect('SELECT id, seen, saved, forwarded_by FROM voicemails').get();
        expect(rows, hasLength(1));
        expect(rows.single.read<String>('id'), 'vm-1');
        // What the mailbox already said is kept.
        expect(rows.single.read<int>('seen'), 1);
        // The new flags describe what the backend reports, so a migrated row
        // carries neither until the next refresh says. A `saved` backfilled as
        // false would claim the control applies to a message the backend may
        // say nothing about.
        // (matcher's `isNull` clashes with drift's SQL `isNull`, so compare to the literal.)
        expect(rows.single.data['saved'], null);
        expect(rows.single.data['forwarded_by'], null);

        await checkDb.close();
      } finally {
        schema.close();
      }
    });

    test('saved accepts null, 0 and 1 and rejects anything else', () async {
      final schema = await verifier.schemaAt(25);
      try {
        final appDatabase = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(appDatabase, 26);
        await appDatabase.close();

        final checkDb = v26.DatabaseAtV26(schema.newConnection());

        Future<void> insert(String id, String saved) => checkDb.customStatement("""
          INSERT INTO voicemails (id, date, duration, sender, receiver, seen, size, type, saved)
          VALUES ('$id', '2026-09-15T10:00:00Z', 1.0, '1', '2', 0, 1, 'voice', $saved)
        """);

        await insert('vm-null', 'NULL');
        await insert('vm-false', '0');
        await insert('vm-true', '1');

        // The column is a boolean, and drift writes the check that says so.
        await expectLater(insert('vm-bad', '2'), throwsA(anything));

        final rows = await checkDb.customSelect('SELECT id FROM voicemails ORDER BY id').get();
        expect(rows.map((r) => r.read<String>('id')), ['vm-false', 'vm-null', 'vm-true']);

        await checkDb.close();
      } finally {
        schema.close();
      }
    });
  });

  group('migration v31 data integrity', () {
    test(
      'moves each newest sync cursor back to just before the oldest stored message, so that it is read again',
      () async {
        final schema = await verifier.schemaAt(30);
        try {
          final oldDb = v30.DatabaseAtV30(schema.newConnection());
          await oldDb.customStatement("""
          INSERT INTO chats (id, type, created_at_remote, updated_at_remote)
          VALUES (7, 'direct', 1756684800, 1756684800), (8, 'direct', 1756684800, 1756684800)
        """);
          // Chat 7 has both cursors; chat 8 was never read back, so it has only a newest one.
          await oldDb.customStatement("""
          INSERT INTO chat_message_sync_cursors (chat_id, cursor_type, timestamp_usec)
          VALUES (7, 'oldest', 1000), (7, 'newest', 9000), (8, 'newest', 5000)
        """);
          await oldDb.close();

          final appDatabase = AppDatabase(schema.newConnection());
          await verifier.migrateAndValidate(appDatabase, 31);
          await appDatabase.close();

          final checkDb = v31.DatabaseAtV31(schema.newConnection());
          final cursors = await checkDb
              .customSelect('SELECT chat_id, cursor_type, timestamp_usec FROM chat_message_sync_cursors ORDER BY 1, 2')
              .get();
          expect(
            [
              for (final row in cursors)
                (row.read<int>('chat_id'), row.read<String>('cursor_type'), row.read<int>('timestamp_usec')),
            ],
            [(7, 'newest', 999), (7, 'oldest', 1000), (8, 'newest', 5000)],
          );
          await checkDb.close();
        } finally {
          schema.close();
        }
      },
    );

    test(
      'keeps stored chat messages and queued sends, and adds the two empty tables of files with their indexes',
      () async {
        final schema = await verifier.schemaAt(30);
        try {
          final oldDb = v30.DatabaseAtV30(schema.newConnection());
          await oldDb.customStatement("""
          INSERT INTO chats (id, type, created_at_remote, updated_at_remote)
          VALUES (7, 'direct', 1756684800, 1756684800)
        """);
          await oldDb.customStatement("""
          INSERT INTO chat_messages (id, id_key, sender_id, chat_id, content,
            created_at_remote_usec, updated_at_remote_usec)
          VALUES (1, 'k1', 'me', 7, 'hello', 100, 100)
        """);
          await oldDb.customStatement("""
          INSERT INTO chat_outbox_messages (id_key, chat_id, content, send_attempts)
          VALUES ('out-1', 7, 'queued', 2)
        """);
          await oldDb.close();

          final appDatabase = AppDatabase(schema.newConnection());
          await verifier.migrateAndValidate(appDatabase, 31);
          await appDatabase.close();

          final checkDb = v31.DatabaseAtV31(schema.newConnection());

          final messages = await checkDb.customSelect('SELECT content FROM chat_messages').get();
          expect(messages.single.read<String>('content'), 'hello');
          final queued = await checkDb.customSelect('SELECT content, send_attempts FROM chat_outbox_messages').get();
          expect(queued.single.read<String>('content'), 'queued');
          expect(queued.single.read<int>('send_attempts'), 2);

          expect(await checkDb.customSelect('SELECT id FROM message_attachments').get(), isEmpty);
          expect(await checkDb.customSelect('SELECT id FROM outbox_attachments').get(), isEmpty);

          final indexes = await checkDb
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE '%attachments_%' AND sql IS NOT NULL",
              )
              .get();
          expect(indexes.map((row) => row.read<String>('name')).toSet(), {
            'message_attachments_chat_message',
            'message_attachments_sms_message',
            'message_attachments_group_mms_message',
            'outbox_attachments_chat_outbox',
            'outbox_attachments_sms_outbox',
            'outbox_attachments_group_mms_outbox',
          });

          // The files of a message go with it, and those of a queued send with its entry.
          await checkDb.customStatement('PRAGMA foreign_keys = ON');
          await checkDb.customStatement("""
          INSERT INTO message_attachments (id, chat_message_id, position, kind, status)
          VALUES ('a1', 1, 0, 'image', 'ready')
        """);
          await checkDb.customStatement("""
          INSERT INTO outbox_attachments (id, chat_outbox_id_key, position, kind, created_at)
          VALUES ('o1', 'out-1', 0, 'image', 1756684800)
        """);
          await checkDb.customStatement('DELETE FROM chat_messages');
          await checkDb.customStatement('DELETE FROM chat_outbox_messages');
          expect(await checkDb.customSelect('SELECT id FROM message_attachments').get(), isEmpty);
          expect(await checkDb.customSelect('SELECT id FROM outbox_attachments').get(), isEmpty);
          await checkDb.close();
        } finally {
          schema.close();
        }
      },
    );
  });
}
