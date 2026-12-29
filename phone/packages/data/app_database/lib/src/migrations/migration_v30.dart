import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v30.dart' as v30;

class MigrationV30 extends Migration {
  const MigrationV30();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // Nothing to backfill: which stored messages have a text is the backend's
    // to say, and the next listing says it.
    final voicemails = v30.Voicemails(db);

    await m.addColumn(voicemails, voicemails.transcriptionAvailable);
    await m.addColumn(voicemails, voicemails.transcription);
  }
}
