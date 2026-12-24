import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:api/api.dart';
// The request the database client prints with its error is not exported;
// the test prints a real one, so that it fails if the library changes the text.
// ignore: implementation_imports
import 'package:drift/src/remote/protocol.dart' show ExecuteQuery, Request, StatementMethod;
import 'package:logging/logging.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:stack_trace/stack_trace.dart';

import 'package:webtrit_phone/common/logging/sql_values.dart';
import 'package:webtrit_phone/utils/crashlytics_utils.dart';

final _url = Uri.parse('https://core.example.com/api/v1/user');

void main() {
  group('which frame an error is blamed on', () {
    StackTrace trace(List<String> lines) => StackTrace.fromString(lines.join('\n'));

    test('the first frame of the app goes on top, and the trace as it was follows whole', () {
      final lines = [
        '#0      _BroadcastStreamController.add (dart:async/broadcast_stream_controller.dart:263)',
        '#1      Bloc.add (package:bloc/src/bloc.dart:97)',
        '#2      PushTokensBloc.retrieveAndStoreFcmToken (package:webtrit_phone/features/push_tokens/bloc/push_tokens_bloc.dart:151)',
        '<asynchronous suspension>',
        '#3      PushTokensBloc._onStarted (package:webtrit_phone/features/push_tokens/bloc/push_tokens_bloc.dart:113)',
      ];

      expect(CrashlyticsUtils.blameAppFrame(trace(lines)).toString(), [lines[2], ...lines].join('\n'));
    });

    test('a frame of one of our own packages is a library frame too', () {
      final lines = [
        '#0      WebtritApiClient._httpClientExecute (package:api/src/api_client.dart:303)',
        '<asynchronous suspension>',
        '#1      WebtritApiClient.getUserVoicemailList (package:api/src/api_client.dart:606)',
        '<asynchronous suspension>',
        '#2      VoicemailRepositoryImpl.fetchVoicemails (package:webtrit_phone/repositories/voicemail/voicemail_repository.dart:208)',
      ];

      expect(CrashlyticsUtils.blameAppFrame(trace(lines)).toString(), [lines[4], ...lines].join('\n'));
    });

    test('the frames of the reporting itself on top are dropped: they are not what the error is about', () {
      final stack = trace([
        '#0      CrashlyticsUtils.recordError (package:webtrit_phone/utils/crashlytics_utils.dart:130)',
        '#1      reportSignalingFailure (package:webtrit_phone/services/signaling/signaling_failure_report.dart:30)',
        '#2      SignalingReconnectController._onEvent (package:webtrit_phone/services/signaling/signaling_reconnect_controller.dart:283)',
      ]);

      expect(
        CrashlyticsUtils.blameAppFrame(stack).toString(),
        [
          '#1      reportSignalingFailure (package:webtrit_phone/services/signaling/signaling_failure_report.dart:30)',
          '#2      SignalingReconnectController._onEvent (package:webtrit_phone/services/signaling/signaling_reconnect_controller.dart:283)',
        ].join('\n'),
      );
    });

    test('an error raised inside the reporting is blamed on the reporting, not on whoever asked for a report', () {
      final lines = [
        '#0      MethodChannelFirebaseCrashlytics.recordError (package:firebase_crashlytics_platform_interface/src/method_channel/method_channel_crashlytics.dart:60)',
        '<asynchronous suspension>',
        '#1      crashlyticsRecordError (package:webtrit_phone/utils/crashlytics_sink/_io.dart:21)',
        '#2      CrashlyticsUtils.recordError (package:webtrit_phone/utils/crashlytics_utils.dart:210)',
        '#3      VoicemailCubit.fetchVoicemails (package:webtrit_phone/features/voicemail/bloc/voicemail_cubit.dart:81)',
      ];

      expect(CrashlyticsUtils.blameAppFrame(trace(lines)).toString(), [lines[2], ...lines].join('\n'));
    });

    test('a trace an isolate client chained together is read like any other', () {
      // What the database client completes a failed request with: the trace of
      // the other isolate, then the trace of the request, as one chain.
      final chain = Chain([
        Trace.parseVM('#0      Sqlite3Delegate.runSelect (package:drift/src/sqlite3/database.dart:150)'),
        Trace.parseVM(
          '#0      DriftCommunication.request (package:drift/src/remote/communication.dart:120)\n'
          '#1      ChatsRepository.upsertChat (package:webtrit_phone/repositories/chats/chats_repository.dart:77)\n'
          '#2      ChatsSyncWorker._conversationsSyncStream (package:webtrit_phone/features/messaging/services/chats_sync_worker.dart:116)',
        ),
      ]);
      expect(chain.toString(), isNot(contains('(package:webtrit_phone/')), reason: 'a chain prints in its own format');

      final lines = CrashlyticsUtils.blameAppFrame(chain).toString().trim().split('\n');

      expect(lines.first, contains('ChatsRepository.upsertChat (package:webtrit_phone/repositories/chats/'));
      expect(lines[1], contains('Sqlite3Delegate.runSelect (package:drift/'));
      expect(lines, hasLength(5));
      expect(lines.every((line) => line.startsWith('#')), isTrue, reason: 'the format the plugin can parse');
    });

    test('a chained trace with no frame of the app is still handed over in a format the plugin reads', () {
      final chain = Chain([
        Trace.parseVM('#0      Sqlite3Delegate.runSelect (package:drift/src/sqlite3/database.dart:150)'),
      ]);

      final handed = CrashlyticsUtils.blameAppFrame(chain).toString().trim();

      expect(handed, startsWith('#'));
      expect(handed, contains('Sqlite3Delegate.runSelect (package:drift/src/sqlite3/database.dart:150'));
    });

    test('a chained trace without symbols is left as it is: rewriting it would lose its addresses', () {
      final chain = Chain([
        Trace.parseVM(
          "build_id: '8deece9b0e5bf1aa541b5a91e171282e'\n"
          '    #00 abs 000000723d6346d5 virt 00000000001ed6d5 _kDartIsolateSnapshotInstructions+0x1e02b5',
        ),
      ]);

      expect(CrashlyticsUtils.blameAppFrame(chain), same(chain));
    });

    test('a trace that starts in the app, has no frame of it, has no symbols or is empty is left as it is', () {
      final cases = <String, StackTrace>{
        'starts in the app': trace([
          '#0      CallBloc.__onCallControlEventStarted (package:webtrit_phone/features/call/bloc/call_bloc.dart:3300)',
          '#1      Bloc.on.<anonymous closure>.handleEvent (package:bloc/src/bloc.dart:226)',
        ]),
        'no frame of the app': trace([
          '#0      Transaction._onTimeout (package:signaling/src/transaction.dart:113)',
          '#1      Timer._createTimer.<anonymous closure> (dart:async-patch/timer_patch.dart:18)',
        ]),
        'no symbols, as an obfuscated build gives': trace([
          'Warning: This VM has been configured to produce stack traces that violate the Dart standard.',
          '*** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***',
          "build_id: '8deece9b0e5bf1aa541b5a91e171282e'",
          '    #00 abs 000000723d6346d5 virt 00000000001ed6d5 _kDartIsolateSnapshotInstructions+0x1e02b5',
          '    #01 abs 000000723d637dd3 virt 00000000001f0dd3 _kDartIsolateSnapshotInstructions+0x1e39b3',
        ]),
        'empty': StackTrace.empty,
      };
      for (final MapEntry(key: reason, value: stack) in cases.entries) {
        expect(CrashlyticsUtils.blameAppFrame(stack), same(stack), reason: reason);
      }
    });
  });

  group('which trace a recorder hands over', () {
    final recordedAt = StackTrace.fromString(
      '#0      CrashlyticsUtils.recordError (package:webtrit_phone/utils/crashlytics_utils.dart:210)\n'
      '#1      ChatsSyncWorker._handleError (package:webtrit_phone/features/messaging/services/chats_sync_worker.dart:290)',
    );
    final libraryOnTop = StackTrace.fromString(
      '#0      Bloc.add (package:bloc/src/bloc.dart:97)\n'
      '#1      PushTokensBloc._onStarted (package:webtrit_phone/features/push_tokens/bloc/push_tokens_bloc.dart:113)',
    );
    const worker =
        '#1      ChatsSyncWorker._handleError (package:webtrit_phone/features/messaging/services/chats_sync_worker.dart:290)';
    const bloc =
        '#1      PushTokensBloc._onStarted (package:webtrit_phone/features/push_tokens/bloc/push_tokens_bloc.dart:113)';

    test('a caught error with no trace, or an empty one, is filed under the place that recorded it', () {
      expect(CrashlyticsUtils.traceOfCaught(null, recordedAt).toString(), worker);
      expect(CrashlyticsUtils.traceOfCaught(StackTrace.empty, recordedAt).toString(), worker);
      expect(CrashlyticsUtils.traceOfCaught(StackTrace.fromString('  \n'), recordedAt).toString(), worker);
    });

    test('a caught or uncaught error with a trace keeps it, the app first', () {
      expect(CrashlyticsUtils.traceOfCaught(libraryOnTop, recordedAt).toString().split('\n').first, bloc);
      expect(CrashlyticsUtils.traceOfUncaught(StateError('x'), libraryOnTop).toString().split('\n').first, bloc);
    });

    test('an uncaught error with an empty trace is filed under its type', () {
      expect(
        CrashlyticsUtils.traceOfUncaught(StateError('x'), StackTrace.empty).toString(),
        '#0      Uncaught.StateError (uncaught_error:1:1)',
      );
    });

    test('an error the framework reports with a library on top gets the app first and keeps the rest', () {
      final details = FlutterErrorDetails(
        exception: StateError('x'),
        stack: libraryOnTop,
        library: 'widgets library',
        context: ErrorDescription('while building'),
      );

      final blamed = CrashlyticsUtils.blamedOnApp(details);

      expect(blamed.stack.toString().split('\n').first, bloc);
      expect(blamed.library, 'widgets library');
      expect(blamed.context.toString(), 'while building');
      expect(blamed.exception, same(details.exception));
    });

    test('an error the framework reports from the app itself is handed over untouched', () {
      final details = FlutterErrorDetails(exception: StateError('x'), stack: StackTrace.fromString(bloc));

      expect(CrashlyticsUtils.blamedOnApp(details), same(details));
    });
  });

  group('an error line of the call plugin', () {
    test('is filed under the native class that logged it, without the timestamp', () {
      final report = CrashlyticsUtils.nativeLogReport(
        '2026-11-13 14:38:15.562 E ForegroundService: startCall(call-id): timeout',
      );

      expect(report.message, 'ForegroundService: startCall(call-id): timeout');
      expect(report.stack.toString(), '#0      Callkeep.ForegroundService (callkeep_native_log:1:1)');
    });

    test('a tag that is not a plain name still gives a frame the console can read', () {
      final report = CrashlyticsUtils.nativeLogReport('2026-11-13 14:38:15.562 E Phone Connection/1: lost');

      expect(report.stack.toString(), '#0      Callkeep.Phone_Connection_1 (callkeep_native_log:1:1)');
      expect(report.message, 'Phone Connection/1: lost');
    });

    test('a line with a tag and nothing after it is still filed under the tag', () {
      final report = CrashlyticsUtils.nativeLogReport('2026-11-13 14:38:15.562 E ForegroundService:');

      expect(report.message, 'ForegroundService:');
      expect(report.stack.toString(), '#0      Callkeep.ForegroundService (callkeep_native_log:1:1)');
    });

    test('a line in another shape is kept whole and filed as unknown', () {
      final report = CrashlyticsUtils.nativeLogReport('java.lang.IllegalStateException at Foo.bar');

      expect(report.message, 'java.lang.IllegalStateException at Foo.bar');
      expect(report.stack.toString(), '#0      Callkeep.Unknown (callkeep_native_log:1:1)');
    });
  });

  test('which builds send reports', () {
    final cases = <(String, bool, String, bool)>[
      ('a build of a brand sends them', false, '1.6.16', true),
      ('the first version of a brand sends them', false, '0.0.1', true),
      ('a debug build does not', true, '1.6.16', false),
      ("a release build nobody gave a version does not: it is a developer's own", false, '0.0.0', false),
    ];
    for (final (reason, debugMode, version, expected) in cases) {
      expect(
        CrashlyticsUtils.collectsReports(debugMode: debugMode, version: version),
        expected,
        reason: reason,
      );
    }
  });

  test('an error nobody caught, or one the framework reports while loading an image', () {
    const imageLibrary = 'image resource service';
    final cases = <(String, Object, String?, UncaughtErrorReport)>[
      (
        'a failed host lookup is the network',
        const SocketException("Failed host lookup: 'core.example.com'"),
        null,
        UncaughtErrorReport.skip,
      ),
      ('a timeout is the network', TimeoutException('no answer'), null, UncaughtErrorReport.skip),
      ('a failed TLS handshake is the network', const HandshakeException('reset'), null, UncaughtErrorReport.skip),
      (
        'a connection the HTTP client lost is the network',
        ClientException('Connection closed before full header was received', _url),
        null,
        UncaughtErrorReport.skip,
      ),
      (
        'a session the server no longer has is expected',
        SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401),
        null,
        UncaughtErrorReport.skip,
      ),
      (
        'an unauthorized answer ends the session the same way',
        UnauthorizedException(url: _url, requestId: 'request-id', statusCode: 401),
        null,
        UncaughtErrorReport.skip,
      ),
      (
        'any other answer of the server is recorded, but the app did not crash',
        RequestFailure(url: _url, requestId: 'request-id', statusCode: 500),
        null,
        UncaughtErrorReport.nonFatal,
      ),
      (
        'a typed failure of an endpoint is an answer of the server too',
        ServerFailureException(url: _url, requestId: 'request-id', statusCode: 502),
        null,
        UncaughtErrorReport.nonFatal,
      ),
      (
        'a defect of the app stays fatal',
        StateError('Cannot add new events after calling close'),
        null,
        UncaughtErrorReport.fatal,
      ),
      ('an error that is not an exception object stays fatal', 'something went wrong', null, UncaughtErrorReport.fatal),
      (
        'a picture the server does not have is not recorded',
        NetworkImageLoadException(statusCode: 404, uri: Uri.parse('https://www.gravatar.com/avatar/x')),
        imageLibrary,
        UncaughtErrorReport.skip,
      ),
      (
        'a picture the network did not deliver is not recorded',
        const SocketException('Connection reset by peer'),
        imageLibrary,
        UncaughtErrorReport.skip,
      ),
      (
        'a picture that cannot be decoded is recorded, but is never fatal',
        Exception('Invalid image data'),
        imageLibrary,
        UncaughtErrorReport.nonFatal,
      ),
      (
        'the same error from another part of the framework stays fatal',
        Exception('Invalid image data'),
        'widgets library',
        UncaughtErrorReport.fatal,
      ),
    ];
    for (final (reason, error, library, expected) in cases) {
      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: library), expected, reason: reason);
    }
  });

  test('an error a feature caught and asks to record', () {
    final sessionMissing = SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401);
    final cases = <(String, Object, bool, bool)>[
      (
        'a user the server no longer has ends the session the same way',
        UserNotFoundException(url: _url, requestId: 'request-id', statusCode: 404),
        true,
        false,
      ),
      (
        'a network failure is recorded when the caller asks for it',
        const SocketException('Connection refused'),
        false,
        true,
      ),
      ('a session rejection is not recorded even then: it is never about the network', sessionMissing, false, false),
    ];
    for (final (reason, error, skipNetwork, expected) in cases) {
      expect(CrashlyticsUtils.isWorthRecording(error, skipNetwork: skipNetwork), expected, reason: reason);
    }
  });

  group('the values of an SQL statement in the text of an error', () {
    const insert = 'INSERT INTO "call_logs" ("direction", "number", "username") VALUES (?, ?, ?)';

    /// What the database client throws when its connection is gone, with the
    /// request printed the way the client prints it.
    String closedConnection(List<Object?> arguments, {int? executor}) {
      final request = Request(3980, ExecuteQuery(StatementMethod.insert, insert, arguments, executor));
      return 'Bad state: Tried to send $request over isolate channel, but the connection was closed!';
    }

    /// The error SQLite raises for a statement it refused, parameters included.
    SqliteException refusedInsert(List<Object?> parameters) {
      final database = sqlite3.openInMemory()..execute('CREATE TABLE contacts (name TEXT NOT NULL, number TEXT);');
      addTearDown(database.close);
      try {
        database.execute('INSERT INTO contacts (name, number) VALUES (?, ?);', parameters);
      } on SqliteException catch (e) {
        return e;
      }
      throw StateError('the insert was expected to be refused');
    }

    test('the arguments of a request of the database client are taken out, the statement stays', () {
      final text = closedConnection([1, '3564', 'Jane Doe']);
      expect(text, contains('Jane Doe'), reason: 'the client prints the arguments');

      expect(
        withoutSqlValues(text),
        'Bad state: Tried to send Request (id = 3980): StatementMethod.insert: $insert with [<removed>] '
        'over isolate channel, but the connection was closed!',
      );
    });

    test('a request inside a transaction keeps the mark of its executor', () {
      final cleaned = withoutSqlValues(closedConnection([1, '3564', 'Jane Doe'], executor: 7));

      expect(cleaned, contains('with [<removed>] (@7) over isolate channel'));
      expect(cleaned, isNot(contains('Jane Doe')));
    });

    test('an argument with a bracket or a comma in it leaves nothing behind', () {
      final cleaned = withoutSqlValues(closedConnection([1, 'Doe, Jane [work]', 'see you at 5]']));

      expect(cleaned, contains('with [<removed>] over isolate channel'));
      expect(cleaned, isNot(contains('Jane')));
      expect(cleaned, isNot(contains('see you')));
    });

    test('the parameters of a statement SQLite refused are taken out, the statement stays', () {
      final error = refusedInsert([null, '+15550100']);
      expect(error.toString(), contains('+15550100'), reason: 'SQLite prints the parameters');

      final cleaned = withoutSqlValues(error.toString());

      expect(cleaned, contains('INSERT INTO contacts (name, number) VALUES (?, ?);, parameters: <removed>'));
      expect(cleaned, contains('NOT NULL constraint failed'));
      expect(cleaned, isNot(contains('+15550100')));
    });

    test('a text with nothing to take out is left as it is', () {
      final noArguments = closedConnection(const []);
      const noParameters =
          'SqliteException(5): while executing, database is locked, database is locked (code 5)\n'
          '  Causing statement: PRAGMA journal_mode=WAL;, parameters: ';
      const noStatement = 'Bad state: Cannot add new events after calling close';

      expect(withoutSqlValues(noArguments), same(noArguments), reason: 'a request without arguments');
      expect(withoutSqlValues(noParameters), noParameters, reason: 'SQLite with no parameters');
      expect(withoutSqlValues(noStatement), same(noStatement), reason: 'a text with no statement');
    });

    test(
      'an error is handed over as it is when there is nothing to take out, as text without the values otherwise',
      () {
        final error = StateError('Cannot add new events after calling close');

        expect(CrashlyticsUtils.reportable(error), same(error));
        expect(CrashlyticsUtils.reportable(null), isNull);

        final refused = refusedInsert([null, '+15550100']);

        final reported = CrashlyticsUtils.reportable(refused);

        expect(reported, isA<String>());
        expect(reported, isNot(contains('+15550100')));
        expect(reported, contains('parameters: <removed>'));
      },
    );

    test('an error that names a socket address is handed over without its session token', () {
      final error = Exception(
        'Connection closed, uri = https://core.example.com/signaling/v1?token=XCP.aB3.k1&force=true',
      );

      expect(
        '${CrashlyticsUtils.reportable(error)}',
        'Exception: Connection closed, uri = https://core.example.com/signaling/v1?token=[REDACTED_TOKEN]&force=true',
      );
    });

    test('an error the framework reports is cleaned too and keeps its trace, or is left as it is', () {
      final stack = StackTrace.current;
      final details = FlutterErrorDetails(
        exception: StateError(closedConnection([1, '3564', 'Jane Doe'])),
        stack: stack,
      );

      final reported = CrashlyticsUtils.reportableDetails(details);

      expect(reported.exceptionAsString(), isNot(contains('Jane Doe')));
      expect(reported.exceptionAsString(), contains('with [<removed>]'));
      expect(reported.stack, same(stack));

      final clean = FlutterErrorDetails(exception: StateError('no element'), stack: StackTrace.current);

      expect(CrashlyticsUtils.reportableDetails(clean), same(clean));
    });
  });

  group('repeats of one error from one place', () {
    StackTrace trace(List<String> lines) => StackTrace.fromString(lines.join('\n'));

    const callBloc = '#0      CallBloc._onStarted (package:webtrit_phone/features/call/bloc/call_bloc.dart:310)';
    const pushTokens =
        '#0      PushTokensBloc._onStarted (package:webtrit_phone/features/push_tokens/bloc/push_tokens_bloc.dart:113)';

    test('are told apart by the type of the error and the frame it is filed under, not by its text', () {
      final key = CrashlyticsUtils.repeatKey(
        StateError('closed'),
        trace([callBloc, '#1      main (file:///main.dart:1)']),
      );

      expect(key, 'StateError|CallBloc._onStarted (package:webtrit_phone/features/call/bloc/call_bloc.dart:310)');

      final first = CrashlyticsUtils.repeatKey(StateError('request 17 failed'), trace([callBloc]));
      final second = CrashlyticsUtils.repeatKey(StateError('request 18 failed'), trace([callBloc]));

      expect(first, second);
      expect(CrashlyticsUtils.repeatKey(TimeoutException('late'), trace([callBloc])), isNot(key));
      expect(CrashlyticsUtils.repeatKey(StateError('closed'), trace([pushTokens])), isNot(key));
    });

    test('the number of the frame does not matter, the frame does', () {
      final first = CrashlyticsUtils.repeatKey(StateError('closed'), trace([callBloc]));
      final renumbered = CrashlyticsUtils.repeatKey(StateError('closed'), trace([callBloc.replaceFirst('#0', '#4')]));

      expect(renumbered, first);
    });

    test('a report says how many were held back before it, and nothing when there were none', () {
      expect(CrashlyticsUtils.heldBackNote(0), isEmpty);
      expect(CrashlyticsUtils.heldBackNote(12), ['held back since the last report of this error from this place: 12']);
    });

    test('an error the framework reports carries the same note next to what the framework collected', () {
      final details = FlutterErrorDetails(
        exception: StateError('closed'),
        informationCollector: () => [ErrorDescription('while building Avatar')],
      );

      final noted = CrashlyticsUtils.withHeldBackNote(details, 4);

      expect(noted.informationCollector!().map((node) => node.toString()), [
        'while building Avatar',
        'held back since the last report of this error from this place: 4',
      ]);
      expect(CrashlyticsUtils.withHeldBackNote(details, 0), same(details));
    });
  });

  test('info and above go into the Crashlytics log, the fine levels do not', () {
    for (final level in [Level.INFO, Level.WARNING, Level.SEVERE, Level.SHOUT]) {
      expect(CrashlyticsUtils.logsToCrashlytics(level), isTrue, reason: level.name);
    }
    for (final level in [Level.CONFIG, Level.FINE, Level.FINER, Level.FINEST]) {
      expect(CrashlyticsUtils.logsToCrashlytics(level), isFalse, reason: level.name);
    }
  });
}
