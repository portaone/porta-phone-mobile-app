import 'package:equatable/equatable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

class _FakeRemote implements RemoteLoggingService {
  @override
  Level minLevel = Level.OFF;

  @override
  void Function()? onMinLevelChanged;

  void sendFrom(Level level) {
    minLevel = level;
    onMinLevelChanged?.call();
  }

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

  late _FakeRemote remote;
  late AppLogger appLogger;
  late Level previousLevel;
  late bool previousStringify;

  setUp(() async {
    // AppLogger sets the root level and Equatable's stringify for the whole process, and the
    // checks run every test file in one: they go back to what they were for the next file.
    previousLevel = Logger.root.level;
    previousStringify = EquatableConfig.stringify;
    remote = _FakeRemote();
    appLogger = await AppLogger.init(config, remote, () => const {});
  });

  tearDown(() async {
    await appLogger.dispose();
    Logger.root.clearListeners();
    Logger.root.level = previousLevel;
    EquatableConfig.stringify = previousStringify;
  });

  test('the root logger follows the configured level while nothing is sent', () {
    expect(Logger.root.level, Level.INFO);
    expect(EquatableConfig.stringify, isFalse);
  });

  test('a lower remote level opens the root logger, and closes it again when sending stops', () {
    remote.sendFrom(Level.FINE);

    expect(Logger.root.level, Level.FINE);
    expect(EquatableConfig.stringify, isTrue);

    remote.sendFrom(Level.OFF);

    expect(Logger.root.level, Level.INFO);
    expect(EquatableConfig.stringify, isFalse);
  });

  test('a higher remote level leaves the configured one', () {
    remote.sendFrom(Level.WARNING);

    expect(Logger.root.level, Level.INFO);
  });

  test('a new local config keeps the lower remote level', () {
    remote.sendFrom(Level.FINER);

    appLogger.applyConfig(const LoggingConfig(logLevel: Level.WARNING, monitorCheckInterval: Duration(seconds: 15)));

    expect(Logger.root.level, Level.FINER);
  });

  test('a new init keeps a listener attached to the root logger before it', () async {
    final records = <LogRecord>[];
    final subscription = Logger.root.onRecord.listen(records.add);
    addTearDown(subscription.cancel);

    final next = await AppLogger.init(config, _FakeRemote(), () => const {});
    addTearDown(next.dispose);
    Logger('test').info('after');

    expect(records.map((r) => r.message), contains('after'));
  });

  test('a new init releases the remote logging of the one before', () async {
    final next = await AppLogger.init(config, _FakeRemote(), () => const {});
    addTearDown(next.dispose);

    expect(remote.disposed, isTrue);
  });
}
