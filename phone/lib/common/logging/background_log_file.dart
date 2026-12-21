import 'dart:io';

import 'package:logging/logging.dart';
import 'package:logging_appenders/logging_appenders.dart';

import 'package:webtrit_phone/common/logging/anonymizing_formatter.dart';
import 'package:webtrit_phone/common/process_role.dart';
import 'package:webtrit_phone/repositories/log_records/log_files.dart';

/// The log file of one background isolate (the FCM handler, the push isolate).
///
/// The UI isolate's file is written by a rotating appender that keeps its own handle
/// and renames files on rotation, so no other isolate may write it. A background
/// isolate writes a file of its own instead ([LogFiles.backgroundPath]); the Logs
/// screen and its export merge it into the main log by time, each line marked with
/// the [role] that wrote it.
///
/// Two isolates of one role can run at once (two calls pushed together), so each file
/// is claimed through a [ProcessRole]: the first claimant writes slot 0, a second one
/// slot 1. Each record is written synchronously: the
/// engine of a background isolate can be destroyed right after its last record, and a
/// buffered sink would lose it.
class BackgroundLogFile extends BaseLogAppender {
  // The main log's format, each line led by the role that wrote it: `[fcm] <time> ...`,
  // and like the main log without credentials.
  BackgroundLogFile._(this.path, this._claim, String role)
    : super(AnonymizingFormatter(wrappedFormatter: DefaultLogRecordFormatter(prefix: '[$role] ')));

  static const maxSlots = 3;
  static const rotateAtSizeBytes = 1024 * 1024;

  /// Claims a file of [files] for [role] and attaches it to the root logger.
  /// Returns `null` when every slot of the role is held by a live isolate.
  ///
  /// A slot nobody holds is taken at once. The holders are probed only when every
  /// slot is held: a push isolate whose engine was destroyed before it released its
  /// slot leaves it recorded, and probing it would hold up the next call's start.
  static Future<BackgroundLogFile?> attach(LogFiles files, String role) async {
    final claims = List.generate(maxSlots, (slot) => ProcessRole('webtrit_log_file_${role}_$slot'));
    var slot = claims.indexWhere((claim) => claim.tryAcquireFree());
    if (slot < 0) {
      slot = 0;
      while (slot < maxSlots && !await claims[slot].tryAcquire()) {
        slot++;
      }
      if (slot == maxSlots) return null;
    }
    return BackgroundLogFile._(files.backgroundPath(role, slot), claims[slot], role)..attachToLogger(Logger.root);
  }

  final String path;
  final ProcessRole _claim;

  @override
  void handle(LogRecord record) {
    try {
      // Opened for each record rather than once: Clear on the Logs screen deletes the
      // file, and a handle kept open would go on writing the deleted one.
      final file = File(path)..writeAsStringSync('${formatter.format(record)}\n', mode: FileMode.append);
      if (file.lengthSync() >= rotateAtSizeBytes) file.renameSync('$path.1');
    } catch (_) {
      // A log write must never break the isolate's work; the console still has the record.
    }
  }

  /// Detaches from the logger and gives the file up to the next isolate of the role.
  @override
  Future<void> dispose() async {
    await super.dispose();
    await _claim.release();
  }
}
