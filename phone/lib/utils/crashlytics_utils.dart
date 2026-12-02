import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show NetworkImageLoadException;

import 'package:api/api.dart';
import 'package:logging/logging.dart';
import 'package:stack_trace/stack_trace.dart';

import 'crashlytics_repeat_guard.dart';
import 'crashlytics_sink/crashlytics_sink.dart';

/// How an error that nothing caught is recorded.
enum UncaughtErrorReport {
  /// Not recorded: it says nothing about the app.
  skip,

  /// Recorded, but not as a crash: the app went on.
  nonFatal,

  /// Recorded as a crash: a defect of the app.
  fatal,
}

/// Small helper around Firebase Crashlytics for consistent context logging.
///
/// The actual Crashlytics calls go through a platform-split sink
/// (`crashlytics_sink/`): native forwards to `FirebaseCrashlytics.instance`,
/// web/unsupported are no-ops. This keeps `firebase_crashlytics` (which has no
/// web implementation) out of the web bundle entirely, instead of guarding each
/// call at runtime.
class CrashlyticsUtils {
  CrashlyticsUtils._();

  static const _appFrame = '(package:webtrit_phone/';

  /// The app's own code that only passes an error on to Crashlytics.
  static const _reportingFrame = '(package:webtrit_phone/utils/crashlytics_';

  /// [stack] with the first frame of the app itself repeated on top.
  ///
  /// Crashlytics files an event under the frame its trace starts with. To it
  /// every Dart frame is the app, so an error thrown inside a library is filed
  /// under the library: every `add` after `close()` under `Bloc.add`, every
  /// failed request under the HTTP client's one method, whichever feature made
  /// the call. One issue then holds unrelated defects and its title follows
  /// the latest event. With the app's own frame first, the event is filed
  /// under the place that has to change.
  ///
  /// The frame is repeated rather than the ones above it dropped: the trace as
  /// it was follows whole, so the report still says what was being called and
  /// in what order. Only the frames of the reporting code itself are dropped
  /// from the top, where they say nothing about the error.
  ///
  /// A trace built by `package:stack_trace` - the database client chains the
  /// trace of its isolate to the trace of the request - is first put into the
  /// VM's format: printed in its own, the plugin reads no frame from it and the
  /// event is grouped by its text alone.
  ///
  /// Left as it is: a trace that already starts in the app, one with no frame
  /// of the app at all, and one without symbols - an obfuscated build gives
  /// addresses, which say nothing about packages on the device.
  static StackTrace blameAppFrame(StackTrace stack) {
    final vm = _vmFormat(stack);
    final all = vm.toString().split('\n');
    final lines = all.skipWhile((line) => line.contains(_reportingFrame)).toList();
    // Below the top a frame of the reporting code counts as the app: an error
    // with one there was raised by the reporting, and belongs to it.
    final first = lines.indexWhere((line) => line.contains(_appFrame));

    if (first > 0) return StackTrace.fromString([lines[first], ...lines].join('\n'));
    return lines.length == all.length ? vm : StackTrace.fromString(lines.join('\n'));
  }

  /// [stack] as the VM prints one, when it is a `package:stack_trace` object.
  ///
  /// A trace of an obfuscated build is kept as it is: the package could read
  /// none of its lines, and printing them back would drop the addresses and
  /// the build id the console needs to symbolicate it.
  static StackTrace _vmFormat(StackTrace stack) {
    final Trace trace;
    switch (stack) {
      case Chain():
        trace = stack.toTrace();
      case Trace():
        trace = stack;
      default:
        return stack;
    }

    return trace.frames.any((frame) => frame is UnparsedFrame) ? stack : trace.vmTrace;
  }

  static bool _hasNoFrames(StackTrace? stack) => stack == null || stack.toString().trim().isEmpty;

  /// The trace a caught error is recorded with: its own with the app's frame
  /// first, or, when it has none - the caller gave none, or an empty one -
  /// the trace of the place that is recording it, [recordedAt].
  @visibleForTesting
  static StackTrace traceOfCaught(StackTrace? given, StackTrace recordedAt) {
    return blameAppFrame(_hasNoFrames(given) ? recordedAt : given!);
  }

  /// The trace an uncaught error is recorded with: its own with the app's
  /// frame first, or, when it arrived with none, [uncaughtTrace].
  @visibleForTesting
  static StackTrace traceOfUncaught(Object error, StackTrace? given) {
    return blameAppFrame(_hasNoFrames(given) ? uncaughtTrace(error) : given!);
  }

  /// [details] with the trace of [traceOfUncaught]: an error the framework
  /// reports is one nothing in the app caught.
  @visibleForTesting
  static FlutterErrorDetails blamedOnApp(FlutterErrorDetails details) {
    final stack = details.stack;
    final blamed = traceOfUncaught(details.exception, stack);

    return identical(blamed, stack) ? details : details.copyWith(stack: blamed);
  }

  /// The trace for an uncaught error that arrived with none.
  ///
  /// Some errors reach the zone without a trace: one raised by a socket
  /// library from a callback, for one. Recorded as they are, they all get the
  /// handler's own frame and so one issue, whatever they are. A frame made of
  /// the error's type gives each kind an issue of its own instead.
  ///
  /// The name is the runtime type's, so in an obfuscated build it is neither
  /// readable nor the same from one build to the next.
  static StackTrace uncaughtTrace(Object error) {
    return StackTrace.fromString('#0      Uncaught.${error.runtimeType} (uncaught_error:1:1)');
  }

  static final _repeats = CrashlyticsRepeatGuard();

  /// What an error is told apart by when its repeats are held back: its type
  /// and the frame it is filed under, which is the first one of [trace].
  ///
  /// The text is left out on purpose. It differs from one occurrence of a
  /// defect to the next - a request id, a row, a time - and what Crashlytics
  /// itself makes one issue of is the frame.
  @visibleForTesting
  static String repeatKey(Object? error, StackTrace trace) {
    final frame = trace.toString().split('\n').firstWhere((line) => line.trim().isNotEmpty, orElse: () => '');

    return '${error.runtimeType}|${frame.replaceFirst(_frameNumber, '')}';
  }

  static final _frameNumber = RegExp(r'^#\d+\s+');

  /// The line a report carries about the reports of the same error from the
  /// same place that were held back before it, or nothing when there were none.
  @visibleForTesting
  static List<String> heldBackNote(int heldBack) {
    return heldBack == 0 ? const [] : ['held back since the last report of this error from this place: $heldBack'];
  }

  /// Whether a log record goes into the Crashlytics log.
  ///
  /// A report carries the last 64 kB of that log. With every record in it,
  /// the fine ones of a call filled that in a second or two, and the report
  /// showed nothing of what led to the event. From `INFO` up it covers minutes.
  static bool logsToCrashlytics(Level level) => level >= Level.INFO;

  /// What stands in a text for the values that were taken out of it.
  static const sqlValuesRemoved = '<removed>';

  /// The arguments of a request the database client prints with its error:
  /// `StatementMethod.insert: INSERT ... VALUES (?, ?) with [1, Jane Doe]`.
  static final _requestArguments = RegExp(r'(StatementMethod\.\w+: .*? with )\[.+\]', dotAll: true);

  /// The parameters SQLite prints after the statement that failed:
  /// `Causing statement: INSERT ... VALUES (?, ?), parameters: 1, Jane Doe`.
  /// They run to the end of the text.
  static final _statementParameters = RegExp(r'(Causing statement.*?, parameters: ).+', dotAll: true);

  /// [text] without the values an SQL statement was run with.
  ///
  /// A database error prints the statement that failed together with what was
  /// bound to it, and that is a row of the user's data: a contact's name and
  /// number, the text of a message. The statement says what failed; the values
  /// do not, and they must not leave the device in a crash report.
  ///
  /// The text is what is cleaned, not the error: the same words arrive as a
  /// `SqliteException`, as the error of the database isolate wrapped by the
  /// client, and as a `StateError` of the client itself.
  @visibleForTesting
  static String withoutSqlValues(String text) {
    if (!text.contains(' with [') && !text.contains(', parameters: ')) return text;

    return text
        .replaceFirstMapped(_requestArguments, (match) => '${match[1]}[$sqlValuesRemoved]')
        .replaceFirstMapped(_statementParameters, (match) => '${match[1]}$sqlValuesRemoved');
  }

  /// [error] as it is handed to Crashlytics, which records its text: the
  /// error itself, or that text [withoutSqlValues] when it held any.
  @visibleForTesting
  static Object? reportable(Object? error) {
    final text = error.toString();
    final cleaned = withoutSqlValues(text);

    return cleaned == text ? error : cleaned;
  }

  /// [details] with the error of [reportable].
  @visibleForTesting
  static FlutterErrorDetails reportableDetails(FlutterErrorDetails details) {
    final error = reportable(details.exception);

    return identical(error, details.exception) ? details : details.copyWith(exception: error);
  }

  /// [details] with [heldBackNote] added to what the framework collected
  /// about the error.
  @visibleForTesting
  static FlutterErrorDetails withHeldBackNote(FlutterErrorDetails details, int heldBack) {
    if (heldBack == 0) return details;

    final collect = details.informationCollector;
    return details.copyWith(
      informationCollector: () => [
        ...?collect?.call(),
        for (final note in heldBackNote(heldBack)) ErrorDescription(note),
      ],
    );
  }

  /// `yyyy-MM-dd HH:mm:ss.SSS <level> <tag>: <message>` - an error line of the
  /// call plugin's native log.
  /// The message may be empty: the line then ends at the colon.
  static final _nativeLogLine = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d+ \S+ (([^:]+):(?: .*)?)$');

  /// What an error line of the call plugin's native log is recorded as: the
  /// line without its timestamp, under a frame made of the native class that
  /// logged it.
  ///
  /// The line has no Dart trace, so it used to take the frame of the function
  /// that forwards the log: every native error in one issue, each with a text
  /// made unique by its timestamp.
  static ({String message, StackTrace stack}) nativeLogReport(String line) {
    final match = _nativeLogLine.firstMatch(line);
    final message = match?.group(1) ?? line;
    final tag = match?.group(2)?.trim().replaceAll(RegExp(r'[^A-Za-z0-9_]+'), '_') ?? 'Unknown';

    return (message: message, stack: StackTrace.fromString('#0      Callkeep.$tag (callkeep_native_log:1:1)'));
  }

  /// Records an error line of the call plugin's native log as a non-fatal
  /// event; see [nativeLogReport].
  static Future<void> recordNativeLogError(String line) async {
    if (kDebugMode) return;

    final report = nativeLogReport(line);
    final heldBack = _repeats.admit(repeatKey(report.message, report.stack));
    if (heldBack == null) return;

    await crashlyticsRecordError(
      report.message,
      report.stack,
      reason: 'native callkeep error',
      information: heldBackNote(heldBack),
    );
  }

  /// The version of a build nobody gave one: the placeholder of `pubspec.yaml`,
  /// which every build of a brand replaces with the brand's own.
  static const unversionedBuild = '0.0.0';

  /// Whether a build sends its reports at all.
  ///
  /// A debug build does not. Neither does a release build that still carries
  /// [unversionedBuild]: it was built on a developer's machine, against a test
  /// backend, and what happens to it there - a crash forced over adb, a call
  /// through a stack that is half up - was landing in the brand's statistics
  /// next to its users'.
  static bool collectsReports({required bool debugMode, required String version}) {
    return !debugMode && version != unversionedBuild;
  }

  /// Returns a stable label for the current execution context.
  /// - Mobile/Desktop: `debugName` if set, otherwise `isolate-<hash>`
  /// - Web: always `web-main` (Flutter Web has no true isolates)
  static String currentIsolateLabel({String webLabel = 'web-main'}) {
    if (kIsWeb) return webLabel;
    final dbg = Isolate.current.debugName;
    return dbg?.isNotEmpty == true ? dbg! : 'isolate-${Isolate.current.hashCode}';
  }

  /// Isolate/platform context as custom-key entries; null values (web) are
  /// skipped by [logAppSettings].
  static Map<String, Object?> isolateInfoKeys() {
    return {
      'isolate_label': currentIsolateLabel(),
      'isolate_debugName': kIsWeb ? null : Isolate.current.debugName,
      'isolate_hash': kIsWeb ? null : Isolate.current.hashCode,
    };
  }

  /// Writes useful isolate/platform context into Crashlytics custom keys.
  static void logIsolateInfo() {
    logAppSettings(isolateInfoKeys());
  }

  /// Binds crash reports to a user id; best-effort like the custom keys.
  static void setUserIdentifier(String identifier) {
    try {
      unawaited(crashlyticsSetUserIdentifier(identifier).catchError((_) {}));
    } catch (_) {
      // Ignored, see _setSafeCustomKey.
    }
  }

  /// Writes application configuration/settings into Crashlytics custom keys
  /// so crash reports carry the context they happened in (versions, feature
  /// flags, user settings). Null values are skipped, so for optional entries
  /// (e.g. remote-config overrides) a missing key means "not set".
  static void logAppSettings(Map<String, Object?> settings) {
    for (final entry in settings.entries) {
      final value = entry.value;
      if (value == null) continue;
      _setSafeCustomKey(entry.key, value);
    }
  }

  /// Convenience wrappers
  static void setKey(String key, Object value) {
    _setSafeCustomKey(key, value);
  }

  static void log(String message) {
    crashlyticsLog(message);
  }

  /// Records an caught error that is needed to be reported, non fatal by default.
  ///
  /// [exception] can be any object that can be transformed into a string, but it's best to use an Exception for proper grouping in Crashlytics.
  /// [stack] is the stack trace associated with the error. If not available, you can use `StackTrace.current` to capture the current stack.
  ///
  /// [fatal] indicates whether this error should be treated as fatal in Crashlytics (affects how it's grouped and displayed in the dashboard).
  ///
  /// [reason] is an optional string providing additional context about the error.
  /// [information] is an optional iterable of objects that can provide extra details about the error, which will be included in report.
  static Future<void> recordError(
    dynamic exception, {
    StackTrace? stack,
    bool fatal = false,
    dynamic reason,
    Iterable<Object> information = const [],
    bool skipInDebug = true,
    bool skipNetwork = true,
  }) async {
    if (kDebugMode && skipInDebug) return;
    if (!isWorthRecording(exception, skipNetwork: skipNetwork)) return;

    // The current trace is taken here, not left to the plugin, so that an
    // error with no trace of its own is filed under the caller.
    final trace = traceOfCaught(stack, StackTrace.current);
    final heldBack = _repeats.admit(repeatKey(exception, trace));
    if (heldBack == null) return;

    await crashlyticsRecordError(
      reportable(exception),
      trace,
      reason: reportable(reason),
      information: [...information, ...heldBackNote(heldBack)],
      fatal: fatal,
    );
  }

  /// Whether [recordError] records [exception].
  ///
  /// A network failure says the device was offline, not that anything is
  /// broken, and is dropped unless the caller sets [skipNetwork] to false.
  ///
  /// A [SessionRejection] is dropped whatever the caller says: it is the
  /// server ending the session, the session's owner acts on every one of them,
  /// and it reaches the `catch` of whichever request happened to be in flight -
  /// a place that can only report it as a failure of its own.
  static bool isWorthRecording(Object? exception, {bool skipNetwork = true}) {
    if (exception is SessionRejection) return false;
    if (skipNetwork && exception != null && _isTransientNetworkError(exception)) return false;

    return true;
  }

  /// [ClientException] is what the HTTP client throws for a connection it
  /// lost; its socket failures are [SocketException]s as well, the rest are not.
  static bool _isTransientNetworkError(Object error) =>
      error is SocketException || error is TimeoutException || error is TlsException || error is ClientException;

  /// The library the framework names when it reports an image that failed to
  /// load or decode.
  static const _imageResourceLibrary = 'image resource service';

  /// Decides how an error that reached a global handler is recorded.
  ///
  /// The global handlers see every error no code caught, and most of those do
  /// not take the app down, so recording all of them as crashes buries the
  /// real ones:
  ///
  /// - a network failure says the device was offline, not that the app is
  ///   broken, and is not recorded;
  /// - a [SessionRejection] is the server ending the session, which the
  ///   session's owner already acts on, and is not recorded either - the two
  ///   that [isWorthRecording] drops for an error a feature caught;
  /// - any other answer of the server is worth seeing, but the app went on;
  /// - an image that failed to load is the same: its source is outside the
  ///   app, so a missing picture is not recorded and a broken one is never a
  ///   crash. [library] is `FlutterErrorDetails.library`, which is how such a
  ///   failure is told from the same exception thrown elsewhere;
  /// - everything else is a defect and stays fatal, so that it is noticed.
  static UncaughtErrorReport uncaughtErrorReport(Object error, {String? library}) {
    if (!isWorthRecording(error)) return UncaughtErrorReport.skip;
    if (error is RequestFailure) return UncaughtErrorReport.nonFatal;

    if (library == _imageResourceLibrary) {
      return error is NetworkImageLoadException ? UncaughtErrorReport.skip : UncaughtErrorReport.nonFatal;
    }

    return UncaughtErrorReport.fatal;
  }

  /// Records an error no code caught - one that reached the zone's handler -
  /// as [uncaughtErrorReport] decides.
  static Future<void> recordUncaughtError(Object error, StackTrace stack, {Object? reason}) async {
    if (kDebugMode) return;

    final report = uncaughtErrorReport(error);
    if (report == UncaughtErrorReport.skip) return;

    final trace = traceOfUncaught(error, stack);
    final heldBack = _repeats.admit(repeatKey(error, trace));
    if (heldBack == null) return;

    await crashlyticsRecordError(
      reportable(error),
      trace,
      reason: reason,
      information: heldBackNote(heldBack),
      fatal: report == UncaughtErrorReport.fatal,
    );
  }

  /// Records an error the framework caught and reported, as
  /// [uncaughtErrorReport] decides.
  static Future<void> recordFlutterError(FlutterErrorDetails details) async {
    if (kDebugMode) return;

    final report = uncaughtErrorReport(details.exception, library: details.library);
    if (report == UncaughtErrorReport.skip) return;

    final blamed = blamedOnApp(details);
    final heldBack = _repeats.admit(repeatKey(details.exception, blamed.stack ?? StackTrace.empty));
    if (heldBack == null) return;

    await crashlyticsRecordFlutterError(
      withHeldBackNote(reportableDetails(blamed), heldBack),
      fatal: report == UncaughtErrorReport.fatal,
    );
  }

  /// Records a diagnostic report: one a person chose to send, or one the app
  /// sends on its own when a call fails to start. Not for an error of the
  /// code.
  ///
  /// The report has no place in the code that means anything, so it is given
  /// a trace of one frame made of [errorGroup], which is what Crashlytics
  /// files it under.
  static Future<void> reportServiceError({
    required String errorDescription,
    required String comment,
    required Map<String, dynamic> diagnostics,
    required Map<String, dynamic> metadata,
    required Map<String, dynamic> extras,
    String errorGroup = 'UserReport.submit',
    String reason = 'Manual User Report via Service',
    bool isFatal = true,
  }) async {
    if (comment.isNotEmpty) {
      _setSafeCustomKey('report_comment', comment);
      crashlyticsLog('Diagnostic Comment: $comment');
    }

    if (diagnostics.isNotEmpty) {
      crashlyticsLog('Diagnostics: $diagnostics');
    }

    // Nulls are written as the literal 'null' (not skipped): a second report
    // in the same session must overwrite the keys of the first, otherwise a
    // field that became null would keep showing the earlier report's value.
    final allKeys = {...metadata, ...extras, ...diagnostics};
    logAppSettings(allKeys.map((key, value) => MapEntry(key, value ?? 'null')));

    final exception = UserDiagnosticReportException(errorDescription);
    final syntheticStackTrace = StackTrace.fromString('#0      $errorGroup (user_diagnostic_report:1:1)');

    await crashlyticsRecordError(
      exception,
      syntheticStackTrace,
      reason: reason,
      fatal: isFatal,
      printDetails: true,
      information: extras.entries.map((e) => '${e.key}: ${e.value}').toList(),
    );
  }

  static void _setSafeCustomKey(String key, dynamic value) {
    final safeValue = (value is String || value is num || value is bool) ? value : value.toString();
    // Context keys are best-effort: losing one must never take the app (or a
    // unit test without an initialized Firebase app) down. The try/catch
    // covers the synchronous throw (uninitialized Firebase), catchError the
    // asynchronous one (platform-channel failure).
    try {
      unawaited(crashlyticsSetCustomKey(key, safeValue).catchError((_) {}));
    } catch (_) {
      // Ignored, see above.
    }
  }
}

class UserDiagnosticReportException implements Exception {
  final String message;

  UserDiagnosticReportException(this.message);

  @override
  String toString() => message;
}
