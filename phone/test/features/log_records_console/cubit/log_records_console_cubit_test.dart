import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/log_records_console/cubit/log_records_console_cubit.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockLogRecordsRepository extends Mock implements LogRecordsRepository {}

class _MockPackageInfo extends Mock implements PackageInfo {}

class _MockAppInfo extends Mock implements AppInfo {}

void main() {
  late _MockLogRecordsRepository repository;

  /// The read of the records, held open by the test.
  late Completer<List<String>> records;

  setUp(() {
    repository = _MockLogRecordsRepository();
    records = Completer<List<String>>();
    when(() => repository.getLogRecords()).thenAnswer((_) => records.future);
  });

  LogRecordsConsoleCubit build() => LogRecordsConsoleCubit(
    logRecordsRepository: repository,
    packageInfo: _MockPackageInfo(),
    appInfo: _MockAppInfo(),
    dateFormat: DateFormat('yyyy-MM-dd'),
    exportFilenamePrefix: 'log',
  );

  test('the records show once they are read', () async {
    final cubit = build();
    addTearDown(cubit.close);

    cubit.load();
    expect(cubit.state, isA<LogRecordsConsoleStateLoading>());

    records.complete(['first', 'second']);
    await pumpEventQueue();

    expect(cubit.state, const LogRecordsConsoleStateSuccess(['first', 'second']));
  });

  test('records read after the screen is left break nothing', () async {
    final cubit = build();

    cubit.load();
    await cubit.close();
    records.complete(['first']);
    await pumpEventQueue();

    expect(cubit.state, isA<LogRecordsConsoleStateLoading>());
  });

  test('a read that fails after the screen is left breaks nothing', () async {
    final cubit = build();

    cubit.load();
    await cubit.close();
    records.completeError(StateError('the log file is gone'));
    await pumpEventQueue();

    expect(cubit.state, isA<LogRecordsConsoleStateLoading>());
  });
}
