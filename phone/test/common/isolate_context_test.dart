import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/log_records/log_files.dart';

import '../mocks/mock_secure_storage.dart';

class _FakeRemote implements RemoteLoggingService {
  @override
  Level minLevel = Level.OFF;

  @override
  void Function()? onMinLevelChanged;

  @override
  void initialize(Map<String, String> labels) {}

  @override
  set readIdentity(RemoteLogIdentity? Function()? read) {}

  bool disposed = false;

  @override
  Future<void> dispose() async => disposed = true;
}

void main() {
  const config = LoggingConfig(logLevel: Level.INFO, monitorCheckInterval: Duration(seconds: 15));

  late Directory dir;
  late LogFiles files;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('isolate_context_test_');
    files = LogFiles('${dir.path}/app_logs.log');
  });

  tearDown(() {
    Logger.root.clearListeners();
    dir.deleteSync(recursive: true);
  });

  test('releaseLogs gives up the log file and sends what remote logging holds', () async {
    final remote = _FakeRemote();
    final logFile = (await BackgroundLogFile.attach(files, 'push'))!;
    final context = IsolateContext(
      secureStorage: MockSecureStorage(),
      logFile: logFile,
      appLogger: await AppLogger.init(config, remote, () => const {}),
    );

    await context.releaseLogs();

    expect(remote.disposed, isTrue);
    final next = (await BackgroundLogFile.attach(files, 'push'))!;
    addTearDown(next.dispose);
    expect(next.path, files.backgroundPath('push', 0));
  });
}
