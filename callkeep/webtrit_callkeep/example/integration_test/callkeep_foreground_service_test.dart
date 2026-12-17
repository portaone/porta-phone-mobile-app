import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'helpers/callkeep_test_helpers.dart';

// ---------------------------------------------------------------------------
// ForegroundService / main-process signaling path - integration tests
//
// These tests cover the scenario where an incoming call arrives via the
// main-process signaling path (ForegroundService.reportNewIncomingCall),
// not via a push notification.
//
// Real-world flow (CallBloc._onCallSignalingEventIncoming):
//   WebSocket incoming_call event received
//   -> CallBloc calls callkeep.reportNewIncomingCall()
//   -> ForegroundService.reportNewIncomingCall()
//       calls tracker.addPending(callId)                   -- synchronous
//       calls PhoneConnectionService.startIncomingCall()   -- async Telecom call
//   -> Telecom calls onCreateIncomingConnection()
//       PhoneConnection is created                         -- synchronous on CS side
//       DidPushIncomingCall broadcast sent via sendBroadcast() -- ASYNC delivery
//   -> CallBloc receives the SDP offer, calls callkeep.answerCall()
//
// The race condition:
//   answerCall() may be called BEFORE the DidPushIncomingCall broadcast is
//   delivered to ForegroundService. At that moment:
//     tracker.exists(callId)   = false   (broadcast not yet processed)
//     tracker.isPending(callId)= true    (addPending was called)
//     connectionManager.getConnection() != null  (CS has the PhoneConnection)
//
//   The fix: check the CS connectionManager before falling back to the deferred
//   answer path, so that answerCall works regardless of broadcast delivery timing.
// ---------------------------------------------------------------------------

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

  // =========================================================================
  // answerCall - broadcast-lag race condition
  //
  // answerCall() is called immediately after reportNewIncomingCall() returns,
  // before the DidPushIncomingCall broadcast has been delivered to
  // ForegroundService. The ForegroundService must fall back to the CS
  // connectionManager to detect the PhoneConnection and answer immediately.
  //
  // Ending and tearing down main-process calls are covered by the call_scenarios file.
  // =========================================================================

  group('main-process signaling path - answerCall timing (Android only)',
      skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('answerCall immediately after reportNewIncomingCall fires performAnswerCall once', (
      WidgetTester _,
    ) async {
      // This is the primary regression test for the broadcast-lag bug.
      // No delay between reportNewIncomingCall and answerCall - exercises the
      // window where tracker.isPending(callId) is true but the CS already has
      // the PhoneConnection.
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }

      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Alice');

      final latch = Completer<String>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !latch.isCompleted) latch.complete(cid);
      };

      // No delay: answerCall is called before DidPushIncomingCall broadcast
      // arrives - this is the race condition the fix addresses.
      await callkeep.answerCall(id);

      final answered = await waitFor(latch.future, label: 'performAnswerCall (immediate)');
      expect(answered, id);

      // Guards against double-answer: the tracker or deferred-answer path must not
      // fire performAnswerCall twice for a single answerCall(). A second callback has
      // no event of its own to wait for: give it a short window.
      await Future.delayed(const Duration(milliseconds: 300));
      expect(
        delegate.answerCallIds.where((c) => c == id).length,
        1,
        reason: 'performAnswerCall must fire exactly once per answerCall()',
      );
    });

    // A separate test, not a second call in the one above: a second ringing call right after
    // the first in the same test can be refused by Telecom (see kTelecomRingingRelease).
    testWidgets('video call: answerCall immediately fires performAnswerCall', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }

      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Dave', hasVideo: true);

      final latch = Completer<String>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !latch.isCompleted) latch.complete(cid);
      };

      await callkeep.answerCall(id);

      final answered = await waitFor(latch.future, label: 'performAnswerCall (video)');
      expect(answered, id);
    });
  });

  // =========================================================================
  // deduplication - main-process path
  //
  // A plain duplicate is covered by the background_services file and the JVM tests
  // (IncomingRegistrationTest), an answered re-report (callIdAlreadyExistsAndAnswered)
  // by the adoption group below.
  // =========================================================================

  group('main-process signaling path - deduplication (Android only)',
      skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('re-report after reject does not cause double performEndCall on tearDown', (WidgetTester _) async {
      // Verifies that removePending() is called when CS rejects the re-report,
      // so tearDown does not see the callId in both getAll() and
      // drainUnconnectedPendingCallIds() and fire performEndCall twice.
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }

      globalTearDownNeeded = false;
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Nick');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      // Simulate CallBloc arriving late with its own reportNewIncomingCall.
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Nick');

      final endLatch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete();
      };

      await callkeep.tearDown();
      await waitFor(endLatch.future, label: 'performEndCall on tearDown');

      // A second performEndCall has no event of its own to wait for: give it a short window.
      await Future.delayed(const Duration(milliseconds: 300));

      expect(
        delegate.endCallIds.where((c) => c == id).length,
        1,
        reason: 'tearDown must fire performEndCall exactly once even after a rejected re-report',
      );
    });
  });

  // =========================================================================
  // cold-start adoption - CALL_ID_ALREADY_EXISTS_AND_ANSWERED branch
  //
  // Regression for the cold-start race where ReplayConnectionStates fires
  // handleCSReportAnswerCall during ForegroundService.onCreate, marking the
  // call as answered in the main-process tracker BEFORE reportNewIncomingCall
  // arrives from the signaling layer (CallBloc.__onCallSignalingEventIncoming).
  //
  // In that state the tracker has isAnswered()==true but exists()==false and
  // isPending()==false. The early check in reportNewIncomingCall returned
  // CALL_ID_ALREADY_EXISTS_AND_ANSWERED immediately - without calling promote()
  // or performAnswerCall - so WebRTC never started and endCall() could not
  // find the call.
  //
  // We exercise the same ALREADY_ANSWERED branch via the observable re-report
  // path: report -> answer (tracker: isAnswered=true, exists=true) -> re-report.
  // The tracker state entering the branch differs only in exists(); the fix
  // code runs identically in both cases. That a re-report after tearDown fires
  // performEndCall only once is the deduplication test above.
  // =========================================================================

  group('cold-start adoption - already-answered re-report (Android only)',
      skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('re-report of already-answered call fires performAnswerCall, and endCall then ends it', (
      WidgetTester _,
    ) async {
      // Regression: the ALREADY_ANSWERED early-exit returned without firing
      // performAnswerCall, so WebRTC never started after cold-start adoption;
      // and promote() was never called, so core.exists(callId) was false and
      // endCall() logged "no connection or pending entry" without firing performEndCall.
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }

      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Oscar');

      final firstAnswerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !firstAnswerLatch.isCompleted) firstAnswerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(firstAnswerLatch.future, label: 'performAnswerCall (first)');

      // Simulate the signaling layer re-reporting the already-answered call
      // (cold-start: reportNewIncomingCall arrives after ReplayConnectionStates
      // already marked the call answered). The ALREADY_ANSWERED branch must
      // fire performAnswerCall directly to trigger WebRTC setup.
      final adoptLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !adoptLatch.isCompleted) adoptLatch.complete();
      };

      final err = await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Oscar');
      expect(err, CallkeepIncomingCallError.callIdAlreadyExistsAndAnswered);

      await waitFor(adoptLatch.future, label: 'performAnswerCall (cold-start adoption)');
      expect(delegate.answerCallIds.where((c) => c == id).length, greaterThanOrEqualTo(2));

      // After adoption, endCall must locate the call (via core.exists()) and
      // fire performEndCall - the primary observable failure before the fix.
      final endLatch = Completer<String>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete(cid);
      };
      await callkeep.endCall(id);

      final ended = await waitFor(endLatch.future, label: 'performEndCall after adoption');
      expect(ended, id);
    });
  });
}
