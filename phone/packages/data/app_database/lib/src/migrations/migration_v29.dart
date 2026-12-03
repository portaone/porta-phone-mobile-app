import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v29.dart' as v29;

class MigrationV29 extends Migration {
  const MigrationV29();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // Every entry an install holds is still being sent - the worker deleted the
    // ones it gave up on - so the column's default, pending, is the truth for
    // all of them and nothing needs a backfill.
    final messages = v29.ChatOutboxMessages(db);
    final edits = v29.ChatOutboxMessageEdits(db);
    final deletes = v29.ChatOutboxMessageDeletes(db);

    await m.addColumn(messages, messages.state);
    // The time an entry was sent: an entry already there gets none and, being
    // pending, is drawn after the stored messages as before.
    await m.addColumn(messages, messages.createdAt);
    await m.addColumn(edits, edits.state);
    await m.addColumn(deletes, deletes.state);
  }
}
