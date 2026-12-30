import '../migration.dart';

import 'migration_v2.dart';
import 'migration_v3.dart';
import 'migration_v4.dart';
import 'migration_v5.dart';
import 'migration_v6.dart';
import 'migration_v7.dart';
import 'migration_v8.dart';
import 'migration_v9.dart';
import 'migration_v10.dart';
import 'migration_v11.dart';
import 'migration_v12.dart';
import 'migration_v13.dart';
import 'migration_v14.dart';
import 'migration_v15.dart';
import 'migration_v16.dart';
import 'migration_v17.dart';
import 'migration_v18.dart';
import 'migration_v19.dart';
import 'migration_v20.dart';
import 'migration_v21.dart';
import 'migration_v22.dart';
import 'migration_v23.dart';
import 'migration_v24.dart';
import 'migration_v25.dart';
import 'migration_v26.dart';
import 'migration_v27.dart';
import 'migration_v28.dart';
import 'migration_v29.dart';
import 'migration_v30.dart';
import 'migration_v31.dart';
import 'migration_v32.dart';
import 'migration_v33.dart';
import 'migration_v34.dart';

extension MigrationsSchemaVersion<T extends Migration> on Iterable<T> {
  int get schemaVersion => length + 1;
}

// Steps that must proceed after each migration add:
// 1. Create a new schema dump and test migration based on the current application database:
//    $ dart run bin/create_new_schema_dump_and_test_migration.dart
// 2. Add necessary tests
const migrations = <Migration>[
  MigrationV2(),
  MigrationV3(),
  MigrationV4(),
  MigrationV5(),
  MigrationV6(),
  MigrationV7(),
  MigrationV8(),
  MigrationV9(),
  MigrationV10(),
  MigrationV11(),
  MigrationV12(),
  MigrationV13(),
  MigrationV14(),
  MigrationV15(),
  MigrationV16(),
  MigrationV17(),
  MigrationV18(),
  MigrationV19(),
  MigrationV20(),
  MigrationV21(),
  MigrationV22(),
  MigrationV23(),
  MigrationV24(),
  MigrationV25(),
  MigrationV26(),
  MigrationV27(),
  MigrationV28(),
  MigrationV29(),
  MigrationV30(),
  MigrationV31(),
  MigrationV32(),
  MigrationV33(),
  MigrationV34(),
];
