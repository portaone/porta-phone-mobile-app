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

  test('a read that answers or fails after the screen is left breaks nothing', () async {
    for (final answer in <void Function(Completer<List<String>>)>[
      (read) => read.complete(['first']),
      (read) => read.completeError(StateError('the log file is gone')),
    ]) {
      records = Completer<List<String>>();
      final cubit = build();

      cubit.load();
      await cubit.close();
      answer(records);
      await pumpEventQueue();

      expect(cubit.state, isA<LogRecordsConsoleStateLoading>());
    }
  });
}
