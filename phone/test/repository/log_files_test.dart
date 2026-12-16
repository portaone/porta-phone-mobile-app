import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/common/logging/background_log_file.dart';
import 'package:webtrit_phone/repositories/log_records/log_files.dart';
import 'package:webtrit_phone/repositories/log_records/log_records_repository.dart';

void main() {
  late Directory dir;
  late LogFiles files;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('log_files_test_');
    files = LogFiles('${dir.path}/app_logs.log');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('LogFiles paths', () {
    test('names the native and background files from the main one', () {
      expect(files.nativePath, '${dir.path}/app_logs_native.log');
      expect(files.backgroundPath('push', 0), '${dir.path}/app_logs_push.log');
      expect(files.backgroundPath('push', 1), '${dir.path}/app_logs_push_1.log');
      expect(files.nativePaths, [
        '${dir.path}/app_logs_native.log',
        '${dir.path}/app_logs_native.log.1',
        '${dir.path}/app_logs_native.log.lock',
      ]);
    });

    test('backgroundPaths lists background logs and their backups, not the main or native ones', () async {
      for (final name in [
        'app_logs.log',
        'app_logs.log.1',
        'app_logs_native.log',
        'app_logs_native.log.1',
        'app_logs_native.log.lock',
        'app_logs_fcm.log',
        'app_logs_push.log',
        'app_logs_push.log.1',
        'other.log',
      ]) {
        File('${dir.path}/$name').writeAsStringSync('x\n');
      }

      expect(await files.backgroundPaths(), [
        '${dir.path}/app_logs_fcm.log',
        '${dir.path}/app_logs_push.log',
        '${dir.path}/app_logs_push.log.1',
      ]);
    });

    test('attachments are the native log and its backup, when they exist', () async {
      expect(await files.attachments(), isEmpty);
      File(files.nativePath).writeAsStringSync('n\n');
      File('${files.nativePath}.1').writeAsStringSync('n\n');

      expect(await files.attachments(), [
        (path: files.nativePath, label: 'callkeep'),
        (path: '${files.nativePath}.1', label: 'callkeep.1'),
      ]);
    });

    test('deleteExtra deletes the background and native files and leaves the main one', () async {
      File(files.mainPath).writeAsStringSync('m\n');
      final extra = [...files.nativePaths, files.backgroundPath('fcm', 0), '${files.backgroundPath('push', 1)}.1'];
      for (final path in extra) {
        File(path).writeAsStringSync('n\n');
      }

      await files.deleteExtra();

      expect(extra.where((path) => File(path).existsSync()), isEmpty);
      expect(File(files.mainPath).existsSync(), isTrue);
    });
  });

  group('LogFiles.merge', () {
    test('returns the main log as it is when there are no background lines', () {
      final main = ['2026-12-01 10:00:02.000000 INFO a - 2', 'trace', '2026-12-01 10:00:01.000000 INFO a - 1'];
      expect(LogFiles.merge(main, [[]]), same(main));
    });

    test('orders records by time, newest first, keeping continuation lines with their record', () {
      final main = ['2026-12-01 10:00:03.000000 INFO ui - three', '2026-12-01 10:00:01.000000 INFO ui - one'];
      final push = [
        '[push] 2026-12-01 10:00:02.000000 SEVERE p - two',
        '### StateError: boom',
        '[push] 2026-12-01 10:00:04.000000 INFO p - four',
      ];

      expect(LogFiles.merge(main, [push]), [
        '[push] 2026-12-01 10:00:04.000000 INFO p - four',
        '2026-12-01 10:00:03.000000 INFO ui - three',
        '### StateError: boom',
        '[push] 2026-12-01 10:00:02.000000 SEVERE p - two',
        '2026-12-01 10:00:01.000000 INFO ui - one',
      ]);
    });
  });

  group('BackgroundLogFile', () {
    final previousLevel = Logger.root.level;
    setUp(() => Logger.root.level = Level.ALL);
    tearDown(() => Logger.root.level = previousLevel);

    test('writes each record at once, marked with its role', () async {
      final file = (await BackgroundLogFile.attach(files, 'fcm'))!;
      addTearDown(file.dispose);

      Logger('Handler').info('onBackgroundMessage: x');

      final lines = File(files.backgroundPath('fcm', 0)).readAsLinesSync();
      expect(lines, hasLength(1));
      expect(
        lines.single,
        matches(RegExp(r'^\[fcm\] \d{4}-\d{2}-\d{2} [\d:.]+ INFO Handler - onBackgroundMessage: x$')),
      );
    });

    test('a second writer of the same role gets a file of its own', () async {
      final first = (await BackgroundLogFile.attach(files, 'push'))!;
      final second = (await BackgroundLogFile.attach(files, 'push'))!;
      addTearDown(first.dispose);
      addTearDown(second.dispose);

      expect(first.path, files.backgroundPath('push', 0));
      expect(second.path, files.backgroundPath('push', 1));
    });

    test('goes on writing the file after Clear deleted it', () async {
      final file = (await BackgroundLogFile.attach(files, 'fcm'))!;
      addTearDown(file.dispose);

      Logger('Handler').info('first push');
      File(file.path).deleteSync();
      Logger('Handler').info('second push');

      expect(File(file.path).readAsLinesSync(), [endsWith('Handler - second push')]);
    });

    test('a file given up goes to the next writer of the role', () async {
      final first = (await BackgroundLogFile.attach(files, 'push'))!;
      await first.dispose();
      final next = (await BackgroundLogFile.attach(files, 'push'))!;
      addTearDown(next.dispose);

      expect(next.path, files.backgroundPath('push', 0));
    });

    test('a slot its holder never gave up is passed over without probing it', () async {
      final dead = ReceivePort()..close();
      IsolateNameServer.registerPortWithName(dead.sendPort, 'webtrit_log_file_push_0');
      addTearDown(() => IsolateNameServer.removePortNameMapping('webtrit_log_file_push_0'));

      final watch = Stopwatch()..start();
      final file = (await BackgroundLogFile.attach(files, 'push'))!;
      addTearDown(file.dispose);

      expect(file.path, files.backgroundPath('push', 1));
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 100)));
    });
  });

  group('LogRecordsFileRepositoryImpl with background logs', () {
    test('getLogRecords holds the background lines and cleanLogs deletes their files', () async {
      final repo = LogRecordsFileRepositoryImpl(files.mainPath);
      addTearDown(repo.dispose);
      File(files.mainPath).writeAsStringSync('2026-12-01 10:00:01.000000 INFO ui - one\n');
      File(files.backgroundPath('push', 0)).writeAsStringSync('[push] 2026-12-01 10:00:02.000000 INFO p - two\n');

      expect(await repo.getLogRecords(), [
        '[push] 2026-12-01 10:00:02.000000 INFO p - two',
        '2026-12-01 10:00:01.000000 INFO ui - one',
      ]);

      await repo.clear();
      expect(File(files.backgroundPath('push', 0)).existsSync(), isFalse);
    });

    test('getLogRecords drops the blank line a background record with a stack trace ends with', () async {
      final repo = LogRecordsFileRepositoryImpl(files.mainPath);
      addTearDown(repo.dispose);
      File(files.backgroundPath('fcm', 0)).writeAsStringSync(
        '[fcm] 2026-12-01 10:00:02.000000 SEVERE h - failed\n'
        '### StateError: Bad state: boom\n'
        '#0      main (file:///x.dart:1:1)\n'
        '\n'
        '[fcm] 2026-12-01 10:00:03.000000 INFO h - after\n',
      );

      expect(await repo.getLogRecords(), [
        '[fcm] 2026-12-01 10:00:03.000000 INFO h - after',
        '#0      main (file:///x.dart:1:1)',
        '### StateError: Bad state: boom',
        '[fcm] 2026-12-01 10:00:02.000000 SEVERE h - failed',
      ]);
    });
  });
}
