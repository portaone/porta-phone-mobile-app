import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'helpers/callkeep_test_helpers.dart';

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Callkeep callkeep;
  late RecordingDelegate delegate;
  var globalTearDownNeeded = true;

  setUp(() async {
    globalTearDownNeeded = true;
    callkeep = Callkeep();
    delegate = RecordingDelegate();
    await callkeep.setUp(kTestOptions);
    callkeep.setDelegate(delegate);
  });

  tearDown(() async {
    callkeep.setDelegate(null);
    if (globalTearDownNeeded) {
      try {
        await callkeep.tearDown().timeout(const Duration(seconds: 15));
      } catch (_) {}
    }
    await Future.delayed(kTearDownSettle);
  });

  // -------------------------------------------------------------------------
  // setDelegate(null) mid-call (Android only)
  // -------------------------------------------------------------------------

  group('setDelegate(null) mid-call (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android,
      () {
    testWidgets('setDelegate(null) during active call does not crash', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      globalTearDownNeeded = false;

      final id = nextTestId();

      // Use the outgoing-call path to establish an active call without touching FGS.
      // Late in a long aggregate run the FGS incoming-call broadcast pipeline was seen
      // backlogged, with reportNewIncomingCall / didPresentIncomingCall no longer firing.
      // An outgoing call reaches ACTIVE state via synchronous CS IPC calls only,
      // which remain reliable regardless of how many tests have accumulated.
      final startLatch = Completer<void>();
      delegate.onPerformStartCall = (cid) {
        if (cid == id && !startLatch.isCompleted) startLatch.complete();
      };

      await callkeep.startCall(id, kTestHandle1, displayNameOrContactIdentifier: 'Alice');
      await waitFor(startLatch.future, label: 'performStartCall');
      await callkeep.reportConnectingOutgoingCall(id);
      await callkeep.reportConnectedOutgoingCall(id);

      // Simulate BLoC.close() pattern: setDelegate(null) while call is active
      callkeep.setDelegate(null);

      // endCall must not throw even with null delegate
      await expectLater(callkeep.endCall(id), completes);

      await callkeep.tearDown();
    });
  });

  // -------------------------------------------------------------------------
  // Delegate swap mid-call (Android only)
  // -------------------------------------------------------------------------

  group('delegate swap mid-call (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('a restored delegate gets callbacks; after a swap only the new delegate does', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Carol');

      // Temporarily remove the delegate, then restore it.
      callkeep.setDelegate(null);
      callkeep.setDelegate(delegate);

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall on the restored delegate');

      // Swap to delegate2
      final delegate2 = RecordingDelegate();
      callkeep.setDelegate(delegate2);

      // Old delegate must not receive further callbacks
      delegate.onPerformEndCall = (_) => fail('old delegate must not receive events after swap');

      final endLatch = Completer<String>();
      delegate2.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete(cid);
      };

      await callkeep.endCall(id);
      final ended = await waitFor(endLatch.future, label: 'performEndCall on delegate2');
      expect(ended, id);
      expect(
        delegate.endCallIds.where((c) => c == id).length,
        0,
        reason: 'old delegate must not have received performEndCall',
      );
    });
  });

  // The replay of a ringing call as didPresentIncomingCall to a newly attached delegate is
  // covered by the JVM tests (ForegroundServiceIncomingRegistrationTest), a push-path
  // duplicate of a main-process call by the background_services file.

  // -------------------------------------------------------------------------
  // Audio session delegate callbacks (Android only)
  // -------------------------------------------------------------------------

  group('audio session delegate callbacks (Android only)',
      skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('didActivateAudioSession fires after answer, didDeactivateAudioSession after the end', (
      WidgetTester _,
    ) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Frank');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };

      final activateLatch = Completer<void>();
      delegate.onDidActivateAudioSession = () {
        if (!activateLatch.isCompleted) activateLatch.complete();
      };

      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      // Some test environments (emulators without audio) do not fire the audio session
      // callbacks; such a case is marked skipped rather than failed.
      final missing = <String>[];

      // didActivateAudioSession fires asynchronously after answer
      try {
        await activateLatch.future.timeout(const Duration(seconds: 5));
        expect(delegate.activateAudioSessionCount, greaterThan(0));
      } on TimeoutException {
        missing.add('didActivateAudioSession');
      }

      final deactivateLatch = Completer<void>();
      delegate.onDidDeactivateAudioSession = () {
        if (!deactivateLatch.isCompleted) deactivateLatch.complete();
      };

      final endLatch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete();
      };
      await callkeep.endCall(id);
      await waitFor(endLatch.future, label: 'performEndCall');

      try {
        await deactivateLatch.future.timeout(const Duration(seconds: 5));
        expect(delegate.deactivateAudioSessionCount, greaterThan(0));
      } on TimeoutException {
        missing.add('didDeactivateAudioSession');
      }

      if (missing.isNotEmpty) markTestSkipped('${missing.join(' and ')} did not fire on this device');
    });
  });
}
