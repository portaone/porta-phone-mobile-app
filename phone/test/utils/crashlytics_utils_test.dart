import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:api/api.dart';
import 'package:stack_trace/stack_trace.dart';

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

    test('a trace that already starts in the app is left as it is', () {
      final stack = trace([
        '#0      CallBloc.__onCallControlEventStarted (package:webtrit_phone/features/call/bloc/call_bloc.dart:3300)',
        '#1      Bloc.on.<anonymous closure>.handleEvent (package:bloc/src/bloc.dart:226)',
      ]);

      expect(CrashlyticsUtils.blameAppFrame(stack), same(stack));
    });

    test('a trace with no frame of the app is left as it is', () {
      final stack = trace([
        '#0      Transaction._onTimeout (package:signaling/src/transaction.dart:113)',
        '#1      Timer._createTimer.<anonymous closure> (dart:async-patch/timer_patch.dart:18)',
      ]);

      expect(CrashlyticsUtils.blameAppFrame(stack), same(stack));
    });

    test('a trace without symbols, as an obfuscated build gives, is left as it is', () {
      final stack = trace([
        'Warning: This VM has been configured to produce stack traces that violate the Dart standard.',
        '*** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***',
        "build_id: '8deece9b0e5bf1aa541b5a91e171282e'",
        '    #00 abs 000000723d6346d5 virt 00000000001ed6d5 _kDartIsolateSnapshotInstructions+0x1e02b5',
        '    #01 abs 000000723d637dd3 virt 00000000001f0dd3 _kDartIsolateSnapshotInstructions+0x1e39b3',
      ]);

      expect(CrashlyticsUtils.blameAppFrame(stack), same(stack));
    });

    test('an empty trace is left as it is', () {
      expect(CrashlyticsUtils.blameAppFrame(StackTrace.empty), same(StackTrace.empty));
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

    test('a caught error with no trace is filed under the place that recorded it', () {
      expect(CrashlyticsUtils.traceOfCaught(null, recordedAt).toString(), worker);
    });

    test('a caught error with an empty trace is filed there too', () {
      expect(CrashlyticsUtils.traceOfCaught(StackTrace.empty, recordedAt).toString(), worker);
      expect(CrashlyticsUtils.traceOfCaught(StackTrace.fromString('  \n'), recordedAt).toString(), worker);
    });

    test('a caught error with a trace keeps it, the app first', () {
      expect(CrashlyticsUtils.traceOfCaught(libraryOnTop, recordedAt).toString().split('\n').first, bloc);
    });

    test('an uncaught error with an empty trace is filed under its type', () {
      expect(
        CrashlyticsUtils.traceOfUncaught(StateError('x'), StackTrace.empty).toString(),
        '#0      Uncaught.StateError (uncaught_error:1:1)',
      );
    });

    test('an uncaught error with a trace keeps it, the app first', () {
      expect(CrashlyticsUtils.traceOfUncaught(StateError('x'), libraryOnTop).toString().split('\n').first, bloc);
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

    test('an error the framework reports with no trace is filed under its type', () {
      final blamed = CrashlyticsUtils.blamedOnApp(FlutterErrorDetails(exception: StateError('x')));

      expect(blamed.stack.toString(), '#0      Uncaught.StateError (uncaught_error:1:1)');
    });

    test('an error the framework reports from the app itself is handed over untouched', () {
      final details = FlutterErrorDetails(exception: StateError('x'), stack: StackTrace.fromString(bloc));

      expect(CrashlyticsUtils.blamedOnApp(details), same(details));
    });
  });

  group('an error that comes with no trace at all', () {
    test('an uncaught one is filed under its own type, not under the handler that caught them all', () {
      expect(
        CrashlyticsUtils.uncaughtTrace(StateError('socket closed')).toString(),
        '#0      Uncaught.StateError (uncaught_error:1:1)',
      );
    });

    test('two types are two issues', () {
      final one = CrashlyticsUtils.uncaughtTrace(StateError('a')).toString();
      final other = CrashlyticsUtils.uncaughtTrace(const FormatException('b')).toString();

      expect(one, isNot(other));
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

    test('two native classes are two issues', () {
      final one = CrashlyticsUtils.nativeLogReport('2026-11-13 14:38:15.562 E ForegroundService: a');
      final other = CrashlyticsUtils.nativeLogReport('2026-11-13 14:38:15.575 E FailedCallsStore: b');

      expect(one.stack.toString(), isNot(other.stack.toString()));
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

  group('which builds send reports', () {
    test('a build of a brand sends them', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: false, version: '1.6.16'), isTrue);
    });

    test('the first version of a brand sends them', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: false, version: '0.0.1'), isTrue);
    });

    test('a debug build does not', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: true, version: '1.6.16'), isFalse);
    });

    test('a release build nobody gave a version does not: it is a developer\'s own', () {
      expect(CrashlyticsUtils.collectsReports(debugMode: false, version: '0.0.0'), isFalse);
    });
  });

  group('an error nobody caught', () {
    test('a failed host lookup is the network, and is not recorded', () {
      const error = SocketException("Failed host lookup: 'core.example.com'");

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('a timeout is the network, and is not recorded', () {
      expect(CrashlyticsUtils.uncaughtErrorReport(TimeoutException('no answer')), UncaughtErrorReport.skip);
    });

    test('a failed TLS handshake is the network, and is not recorded', () {
      expect(CrashlyticsUtils.uncaughtErrorReport(const HandshakeException('reset')), UncaughtErrorReport.skip);
    });

    test('a connection the HTTP client lost is the network, and is not recorded', () {
      final error = ClientException('Connection closed before full header was received', _url);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('a session the server no longer has is expected, and is not recorded', () {
      final error = SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('an unauthorized answer ends the session the same way, and is not recorded', () {
      final error = UnauthorizedException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.skip);
    });

    test('any other answer of the server is recorded, but the app did not crash', () {
      final error = RequestFailure(url: _url, requestId: 'request-id', statusCode: 500);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.nonFatal);
    });

    test('a typed failure of an endpoint is an answer of the server too', () {
      final error = ServerFailureException(url: _url, requestId: 'request-id', statusCode: 502);

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.nonFatal);
    });

    test('a defect of the app stays fatal', () {
      final error = StateError('Cannot add new events after calling close');

      expect(CrashlyticsUtils.uncaughtErrorReport(error), UncaughtErrorReport.fatal);
    });

    test('an error that is not an exception object stays fatal', () {
      expect(CrashlyticsUtils.uncaughtErrorReport('something went wrong'), UncaughtErrorReport.fatal);
    });
  });

  group('an error a feature caught and asks to record', () {
    test('a session the server no longer has is expected, and is not recorded', () {
      final error = SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.isWorthRecording(error), isFalse);
    });

    test('a user the server no longer has ends the session the same way', () {
      final error = UserNotFoundException(url: _url, requestId: 'request-id', statusCode: 404);

      expect(CrashlyticsUtils.isWorthRecording(error), isFalse);
    });

    test('a network failure is not recorded', () {
      expect(CrashlyticsUtils.isWorthRecording(const SocketException('Connection refused')), isFalse);
    });

    test('a network failure is recorded when the caller asks for it', () {
      const error = SocketException('Connection refused');

      expect(CrashlyticsUtils.isWorthRecording(error, skipNetwork: false), isTrue);
    });

    test('a session rejection is not recorded even then: it is never about the network', () {
      final error = SessionMissingException(url: _url, requestId: 'request-id', statusCode: 401);

      expect(CrashlyticsUtils.isWorthRecording(error, skipNetwork: false), isFalse);
    });

    test('any other answer of the server is recorded', () {
      final error = RequestFailure(url: _url, requestId: 'request-id', statusCode: 500);

      expect(CrashlyticsUtils.isWorthRecording(error), isTrue);
    });

    test('a defect of the app is recorded', () {
      expect(CrashlyticsUtils.isWorthRecording(StateError('bad state')), isTrue);
    });

    test('an error that is not an exception object is recorded', () {
      expect(CrashlyticsUtils.isWorthRecording('ICE failed'), isTrue);
    });
  });

  group('an error the framework reports while loading an image', () {
    const imageLibrary = 'image resource service';

    test('a picture the server does not have is not recorded', () {
      final error = NetworkImageLoadException(statusCode: 404, uri: Uri.parse('https://www.gravatar.com/avatar/x'));

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: imageLibrary), UncaughtErrorReport.skip);
    });

    test('a picture the network did not deliver is not recorded', () {
      const error = SocketException('Connection reset by peer');

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: imageLibrary), UncaughtErrorReport.skip);
    });

    test('a picture that cannot be decoded is recorded, but is never fatal', () {
      final error = Exception('Invalid image data');

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: imageLibrary), UncaughtErrorReport.nonFatal);
    });

    test('the same error from another part of the framework stays fatal', () {
      final error = Exception('Invalid image data');

      expect(CrashlyticsUtils.uncaughtErrorReport(error, library: 'widgets library'), UncaughtErrorReport.fatal);
    });
  });
}
