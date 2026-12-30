import 'package:flutter/foundation.dart';

import 'package:path_provider/path_provider.dart';

import 'package:webtrit_phone/repositories/log_records/log_files.dart';

class AppPath {
  static Future<AppPath> init() async {
    if (kIsWeb) {
      // TODO(web): no filesystem on web; path_provider is unimplemented there.
      // Paths stay empty - the drift WasmDatabase ignores the db path and
      // file-based logging is disabled on web (see bootstrap).
      return AppPath._('', '', '');
    }
    final appDocDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();
    final supportDir = await getApplicationSupportDirectory();
    return AppPath._(appDocDir.path, tempDir.path, supportDir.path);
  }

  AppPath._(this._applicationDocumentsPath, this._temporaryPath, this._applicationSupportPath);

  final String _applicationDocumentsPath;
  final String _temporaryPath;
  final String _applicationSupportPath;

  String get applicationDocumentsPath => _applicationDocumentsPath;

  String get temporaryPath => _temporaryPath;

  String get logFilePath => '$_applicationDocumentsPath/app_logs.log';

  /// Every file of the app's log, named from [logFilePath].
  LogFiles get logFiles => LogFiles(logFilePath);

  /// Absolute path to the native (Kotlin) log buffer written by the callkeep_core process.
  ///
  /// This is the single source of truth for the native log path. Pass it to
  /// [NativeLogForwarder] on startup so Flutter can watch the file and forward
  /// new lines into the shared Flutter log and remote logging service.
  String get nativeLogFilePath => logFiles.nativePath;

  String get mediaCacheBasePath => '$temporaryPath/media_cache';

  /// Where the recordings of calls are kept once fetched; apart from the
  /// voicemail audio, so each is sized and cleared on its own.
  String get callRecordingsCacheBasePath => '$temporaryPath/call_recordings';

  /// Where the app keeps what it cannot lose and the user does not browse:
  /// the files of messages not sent yet. The OS does not purge it, and it is
  /// kept out of the user's documents.
  String get applicationSupportPath => _applicationSupportPath;

  /// The files of messages not sent yet, a folder per file.
  String get outboxAttachmentsPath => '$_applicationSupportPath/outbox';

  /// The downloaded files and thumbnails of attachments: under the temporary
  /// directory, so the OS may purge it when the device runs short, and apart
  /// from [mediaCacheBasePath], which is the voicemail's.
  String get attachmentsCachePath => '$temporaryPath/attachments';
}
