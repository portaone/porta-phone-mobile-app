import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/repositories/log_records/log_files.dart';

void main() {
  late Directory dir;
  late LogFiles files;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('log_files_test_');
    files = LogFiles('${dir.path}/app_logs.log');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('LogFiles paths', () {
    test('names the native files from the main one', () {
      expect(files.nativePath, '${dir.path}/app_logs_native.log');
      expect(files.nativePaths, [
        '${dir.path}/app_logs_native.log',
        '${dir.path}/app_logs_native.log.1',
        '${dir.path}/app_logs_native.log.lock',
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

    test('deleteNative deletes the native files and leaves the main one', () async {
      File(files.mainPath).writeAsStringSync('m\n');
      for (final path in files.nativePaths) {
        File(path).writeAsStringSync('n\n');
      }

      await files.deleteNative();

      expect(files.nativePaths.where((path) => File(path).existsSync()), isEmpty);
      expect(File(files.mainPath).existsSync(), isTrue);
    });
  });
}
