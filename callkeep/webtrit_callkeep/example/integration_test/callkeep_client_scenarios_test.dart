import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'helpers/callkeep_test_helpers.dart';

// ---------------------------------------------------------------------------
// Standard setUp helper
// ---------------------------------------------------------------------------

Future<void> _doSetUp(Callkeep callkeep) async {
  await callkeep.setUp(kTestOptions);
}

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
    await _doSetUp(callkeep);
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
  // answerCall idempotency (Android only)
  //
  // answerCall on a call ended via endCall, and endCall after reportEndCall, are
  // covered by the call_scenarios file.
  // -------------------------------------------------------------------------

  group('answerCall idempotency (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('answerCall twice fires performAnswerCall exactly once', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Alice');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall first');

      // Wait until the main process holds the call as answered
      final conn = await waitForConnectionState(id, CallkeepConnectionState.stateActive);
      expect(conn, isNotNull, reason: 'the answered call must become active');

      // Second answerCall on the same call - must not crash regardless of error value
      await expectLater(callkeep.answerCall(id), completes);

      // performAnswerCall must have fired exactly once
      expect(
        delegate.answerCallIds.where((c) => c == id).length,
        1,
        reason: 'performAnswerCall must fire exactly once',
      );
    });
  });

  // -------------------------------------------------------------------------
  // WebtritCallkeepSound ringback (Android only)
  // -------------------------------------------------------------------------

  group('WebtritCallkeepSound ringback (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android,
      () {
    testWidgets('stopRingbackSound when not playing, playRingbackSound and stopRingbackSound complete', (
      WidgetTester _,
    ) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      await expectLater(WebtritCallkeepSound().stopRingbackSound(), completes);
      await expectLater(WebtritCallkeepSound().playRingbackSound(), completes);
      await expectLater(WebtritCallkeepSound().stopRingbackSound(), completes);
    });
  });

  // -------------------------------------------------------------------------
  // performAnswerCall returning false (Android only)
  //
  // A perform* delegate method returns false to refuse. Android discards that
  // answer for performAnswerCall: the call is answered all the same, and a
  // refusal never ends the call.
  // -------------------------------------------------------------------------

  group('performAnswerCall returning false (Android only)',
      skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('performAnswerCall returning false leaves the call answered, not ended', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      final id = nextTestId();

      final asked = Completer<void>();
      delegate.performAnswerCallOverride = (cid) {
        if (cid == id && !asked.isCompleted) asked.complete();
        return Future.value(false);
      };

      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Dan');
      await callkeep.answerCall(id);
      await waitFor(asked.future, label: 'performAnswerCall');

      final conn = await waitForConnectionState(id, CallkeepConnectionState.stateActive);
      expect(conn, isNotNull, reason: 'the call must stay answered after the delegate refused');
      expect(delegate.endCallIds.where((c) => c == id), isEmpty, reason: 'a refusal must not end the call');
    });
  });

  // -------------------------------------------------------------------------
  // performEndCall override contract (Android only)
  // -------------------------------------------------------------------------

  group('performEndCall override contract (Android only)',
      skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('performEndCall async override runs; returning false still lets endCall complete', (
      WidgetTester _,
    ) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }

      Future<String> answeredCall(String displayName) async {
        final id = nextTestId();
        await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: displayName);

        final answerLatch = Completer<void>();
        delegate.onPerformAnswerCall = (cid) {
          if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
        };
        await callkeep.answerCall(id);
        await waitFor(answerLatch.future, label: 'performAnswerCall');
        return id;
      }

      // Async work in the override (e.g. sending SIP DECLINE) must run.
      final id = await answeredCall('Frank');

      final signalingDone = Completer<void>();
      delegate.performEndCallOverride = (cid, _) async {
        // Simulated signaling work: the fixed delay is the work itself, not a wait.
        await Future.delayed(const Duration(milliseconds: 400));
        if (cid == id && !signalingDone.isCompleted) signalingDone.complete();
        return true;
      };

      await callkeep.endCall(id);

      // Android may not await performEndCall before completing endCall (fire-and-forget via
      // IPC): wait up to 1 s for the override to finish.
      if (!signalingDone.isCompleted) {
        await signalingDone.future.timeout(
          const Duration(seconds: 1),
          onTimeout: () {}, // checked below
        );
      }
      expect(
        signalingDone.isCompleted,
        isTrue,
        reason: 'performEndCall override must have been called for endCall to proceed',
      );

      // A refusal from performEndCall must not keep endCall from completing.
      final refusedId = await answeredCall('Grace');
      delegate.performEndCallOverride = (_, __) => Future.value(false);

      await expectLater(callkeep.endCall(refusedId), completes);
    });
  });
}
