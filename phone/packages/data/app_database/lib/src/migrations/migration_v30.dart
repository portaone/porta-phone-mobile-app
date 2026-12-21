import 'package:drift/drift.dart';

import '../app_database.dart';
import '../migration.dart';

import 'generated/schema_v30.dart' as v30;

class MigrationV30 extends Migration {
  const MigrationV30();

  @override
  Future<void> execute(AppDatabase db, Migrator m) async {
    // A stored notification now says which kind of conversation it is of: a
    // chat and an SMS conversation can share an id. The rows only let the app
    // take back a notification it showed, and the kind of an old one cannot be
    // told, so they go; such a notification stays on screen until the user
    // clears it.
    await m.deleteTable('active_messaging_notifications');
    await m.createTable(v30.ActiveMessagingNotifications(db));
  }
}
