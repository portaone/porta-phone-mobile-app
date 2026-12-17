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

  /// The log of one background isolate (the FCM handler, the push isolate), e.g.
  /// `app_logs_push.log`; a second isolate of the same [role] running at once writes
  /// [slot] 1 (`app_logs_push_1.log`). Only the UI isolate writes [mainPath]: its
  /// rotating appender keeps its own handle and renames files, so a second writer
  /// would lose lines.
  String backgroundPath(String role, int slot) => slot == 0 ? '${_stem}_$role.log' : '${_stem}_${role}_$slot.log';

  /// The background logs on disk, each with its rotated backup when there is one.
  Future<List<String>> backgroundPaths() async {
    final directory = File(mainPath).parent;
    if (!await directory.exists()) return const [];
    final prefix = '${_stem}_';
    final paths = await directory
        .list()
        .where((entry) => entry is File)
        .map((entry) => entry.path)
        .where(
          (path) =>
              path.startsWith(prefix) &&
              !path.startsWith(nativePath) &&
              (path.endsWith('.log') || path.endsWith('.log.1')),
        )
        .toList();
    return paths..sort();
  }

  /// Merges the main log, as the Logs screen reads it (newest line first), with the
  /// background logs (each in file order) into one log, newest record first.
  ///
  /// Records are ordered by the time they start with; a line without one (a stack
  /// trace, an error) stays with the record above it. With no background lines the
  /// main log is returned as it is.
  static List<String> merge(List<String> mainNewestFirst, List<List<String>> background) {
    if (background.every((lines) => lines.isEmpty)) return mainNewestFirst;
    final keyed = <({String time, int source, int index, String line})>[];
    void add(Iterable<String> lines, int source) {
      var time = '';
      var index = 0;
      for (final line in lines) {
        final match = _recordTime.firstMatch(line);
        if (match != null) time = match.group(1)!;
        keyed.add((time: time, source: source, index: index++, line: line));
      }
    }

    add(mainNewestFirst.reversed, 0);
    for (var i = 0; i < background.length; i++) {
      add(background[i], i + 1);
    }
    keyed.sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      if (byTime != 0) return byTime;
      final bySource = a.source.compareTo(b.source);
      return bySource != 0 ? bySource : a.index.compareTo(b.index);
    });
    return [for (final entry in keyed.reversed) entry.line];
  }

  // A record starts with its time, after the `[role] ` a background log leads it with.
  static final _recordTime = RegExp(r'^(?:\[\w+\] )?(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d+)');

  /// The native log, its single rotated backup and its cross-process lock file:
  /// everything the native logger leaves on disk.
  List<String> get nativePaths => [nativePath, '$nativePath.1', '$nativePath.lock'];

  /// The files the export attaches beside the records, in the order they are attached,
  /// each with the label its attachment is named by.
  Future<List<({String path, String label})>> attachments() async => [
    for (final (path, label) in [(nativePath, 'callkeep'), ('$nativePath.1', 'callkeep.1')])
      if (await File(path).exists()) (path: path, label: label),
  ];

  /// Deletes every file of the log but the main one and its rotations, which their
  /// appender deletes itself: the background logs and the native files.
  Future<void> deleteExtra({void Function(String path, Object error)? onError}) async {
    for (final path in [...await backgroundPaths(), ...nativePaths]) {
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
