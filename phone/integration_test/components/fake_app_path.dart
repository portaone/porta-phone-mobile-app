import 'dart:io';

import 'package:webtrit_phone/data/app_path.dart';
import 'package:webtrit_phone/repositories/log_records/log_files.dart';

/// A fake implementation of [AppPath] for testing purposes.
///
/// It creates real temporary directories in the system, allowing
/// SQLite databases and other file operations to function correctly
/// without polluting the main application directory.
class FakeAppPath implements AppPath {
  /// Creates an isolated temporary directory for the test.
  factory FakeAppPath() {
    final rootDir = Directory.systemTemp.createTempSync('webtrit_test_');
    return FakeAppPath._(rootDir);
  }

  FakeAppPath._(this._root);

  final Directory _root;

  @override
  String get applicationDocumentsPath => _root.path;

  @override
  String get temporaryPath => '${_root.path}/temp';

  @override
  String get logFilePath => '${_root.path}/app_logs.log';

  @override
  LogFiles get logFiles => LogFiles(logFilePath);

  @override
  String get nativeLogFilePath => '${_root.path}/app_logs_native.log';

  @override
  String get mediaCacheBasePath => '$temporaryPath/media_cache';

  @override
  String get callRecordingsCacheBasePath => '$temporaryPath/call_recordings';

  @override
  String get applicationSupportPath => '${_root.path}/support';

  @override
  String get outboxAttachmentsPath => '$applicationSupportPath/outbox';

  @override
  String get attachmentsCachePath => '$temporaryPath/attachments';

  /// Deletes the temporary directory and all its contents.
  void cleanup() {
    if (_root.existsSync()) {
      try {
        _root.deleteSync(recursive: true);
      } catch (e, st) {
        stderr.writeln('FakeAppPath.cleanup: failed to delete temporary directory at ${_root.path}: $e');
        stderr.writeln(st);
      }
    }
  }
}
