import 'dart:io';

/// The files that make up the app's log, named from the main one.
///
/// Every reader and writer of the log takes its paths from here: the UI isolate's
/// rotating appender ([mainPath]), the native callkeep logger ([nativePath]), the Logs
/// screen and its export, and the cleanup. A file added to the log is added here once,
/// and the export and the cleanup follow.
class LogFiles {
  const LogFiles(this.mainPath);

  /// The log the UI isolate writes and the Logs screen shows, e.g. `app_logs.log`.
  final String mainPath;

  String get _stem => mainPath.endsWith('.log') ? mainPath.substring(0, mainPath.length - 4) : mainPath;

  /// The native (Kotlin) log written by the callkeep plugin in both of its processes,
  /// e.g. `app_logs_native.log`. Kotlin writes only this file, so the two processes
  /// never contend with the Dart writers on one file.
  String get nativePath => mainPath.endsWith('.log') ? '${_stem}_native.log' : '${mainPath}_native';

  /// The native log, its single rotated backup and its cross-process lock file:
  /// everything the native logger leaves on disk.
  List<String> get nativePaths => [nativePath, '$nativePath.1', '$nativePath.lock'];

  /// The files the export attaches beside the records, in the order they are attached,
  /// each with the label its attachment is named by.
  Future<List<({String path, String label})>> attachments() async => [
    for (final (path, label) in [(nativePath, 'callkeep'), ('$nativePath.1', 'callkeep.1')])
      if (await File(path).exists()) (path: path, label: label),
  ];

  /// Deletes the native files. The main file and its rotations belong to their
  /// appender, which deletes them itself.
  Future<void> deleteNative({void Function(String path, Object error)? onError}) async {
    for (final path in nativePaths) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (e) {
        onError?.call(path, e);
      }
    }
  }

  /// The lines of a log file in the order they were written, as the Logs screen shows
  /// them: trimmed, without the blank line a stack trace ends with.
  static Future<List<String>> readLines(File file) async => [
    for (final line in await file.readAsLines())
      if (line.trim().isNotEmpty) line.trim(),
  ];
}
