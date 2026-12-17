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
  // Full state machine: answer -> hold -> mute -> unmute -> unhold -> end
  // -------------------------------------------------------------------------

  group('full state machine: answer -> hold -> mute -> unmute -> unhold -> end', () {
    testWidgets('all 6 steps verified with individual latches', (WidgetTester _) async {
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Alice');

      // Step 1: answer
      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      // Step 2: hold
      final holdLatch = Completer<void>();
      delegate.onPerformSetHeld = (cid, onHold) {
        if (cid == id && onHold && !holdLatch.isCompleted) holdLatch.complete();
      };
      await callkeep.setHeld(id, onHold: true);
      await waitFor(holdLatch.future, label: 'performSetHeld(true)');

      // Step 3: mute (filter for muted: true to skip system-initiated false)
      final muteLatch = Completer<void>();
      delegate.onPerformSetMuted = (cid, muted) {
        if (cid == id && muted && !muteLatch.isCompleted) muteLatch.complete();
      };
      await callkeep.setMuted(id, muted: true);
      await waitFor(muteLatch.future, label: 'performSetMuted(true)');

      // Step 4: unmute
      final unmuteLatch = Completer<void>();
      delegate.onPerformSetMuted = (cid, muted) {
        if (cid == id && !muted && !unmuteLatch.isCompleted) unmuteLatch.complete();
      };
      await callkeep.setMuted(id, muted: false);
      await waitFor(unmuteLatch.future, label: 'performSetMuted(false)');

      // Step 5: unhold
      final unholdLatch = Completer<void>();
      delegate.onPerformSetHeld = (cid, onHold) {
        if (cid == id && !onHold && !unholdLatch.isCompleted) unholdLatch.complete();
      };
      await callkeep.setHeld(id, onHold: false);
      await waitFor(unholdLatch.future, label: 'performSetHeld(false)');

      // Step 6: end
      final endLatch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete();
      };
      await callkeep.endCall(id);
      await waitFor(endLatch.future, label: 'performEndCall');

      // Verify event ordering
      expect(delegate.answerCallIds.contains(id), isTrue);
      expect(delegate.holdEvents.any((e) => e.callId == id && e.onHold), isTrue);
      expect(delegate.holdEvents.any((e) => e.callId == id && !e.onHold), isTrue);
      expect(delegate.muteEvents.any((e) => e.callId == id && e.muted), isTrue);
      expect(delegate.muteEvents.any((e) => e.callId == id && !e.muted), isTrue);
      expect(delegate.endCallIds.contains(id), isTrue);

      // App-initiated answer, hold and end each fire exactly once. Android may add
      // system-initiated mute callbacks (e.g. on a hold change), so mute is not counted.
      expect(delegate.answerCallIds.where((c) => c == id).length, 1);
      expect(delegate.holdEvents.where((e) => e.callId == id && e.onHold).length, 1);
      expect(delegate.endCallIds.where((c) => c == id).length, 1);

      // hold(true) must come before hold(false)
      final holdTrueIdx = delegate.holdEvents.indexWhere((e) => e.callId == id && e.onHold);
      final holdFalseIdx = delegate.holdEvents.indexWhere((e) => e.callId == id && !e.onHold);
      expect(holdTrueIdx, lessThan(holdFalseIdx));
    });
  });

  // -------------------------------------------------------------------------
  // Controls while on hold (Android only)
  // -------------------------------------------------------------------------

  group('controls while on hold (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('mute, unmute and DTMF while held each fire their callback', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Bob');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      // Hold first
      final holdLatch = Completer<void>();
      delegate.onPerformSetHeld = (cid, onHold) {
        if (cid == id && onHold && !holdLatch.isCompleted) holdLatch.complete();
      };
      await callkeep.setHeld(id, onHold: true);
      await waitFor(holdLatch.future, label: 'performSetHeld(true)');

      // Mute while held
      final muteLatch = Completer<({String callId, bool muted})>();
      delegate.onPerformSetMuted = (cid, muted) {
        if (cid == id && muted && !muteLatch.isCompleted) {
          muteLatch.complete((callId: cid, muted: muted));
        }
      };
      await callkeep.setMuted(id, muted: true);

      final muteEvent = await waitFor(muteLatch.future, label: 'performSetMuted(true) while held');
      expect(muteEvent.callId, id);
      expect(muteEvent.muted, isTrue);

      // Unmute while held
      final unmuteLatch = Completer<({String callId, bool muted})>();
      delegate.onPerformSetMuted = (cid, muted) {
        if (cid == id && !muted && !unmuteLatch.isCompleted) {
          unmuteLatch.complete((callId: cid, muted: muted));
        }
      };
      await callkeep.setMuted(id, muted: false);

      final unmuteEvent = await waitFor(unmuteLatch.future, label: 'performSetMuted(false) while held');
      expect(unmuteEvent.callId, id);
      expect(unmuteEvent.muted, isFalse);

      // DTMF while held
      final dtmfLatch = Completer<({String callId, String key})>();
      delegate.onPerformSendDTMF = (cid, key) {
        if (cid == id && !dtmfLatch.isCompleted) dtmfLatch.complete((callId: cid, key: key));
      };
      await callkeep.sendDTMF(id, '5');

      final dtmfEvent = await waitFor(dtmfLatch.future, label: 'performSendDTMF while held');
      expect(dtmfEvent.callId, id);
      expect(dtmfEvent.key, '5');
    });
  });

  // -------------------------------------------------------------------------
  // Two-call hold swap (Android only)
  // -------------------------------------------------------------------------

  group('two-call hold swap (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('hold call1, answer call2, DTMF on call2 only, unhold call1', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      final id1 = nextTestId();
      final id2 = nextTestId();

      await callkeep.reportNewIncomingCall(id1, kTestHandle1, displayName: 'Eve');

      // Answer id1
      final answer1Latch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id1 && !answer1Latch.isCompleted) answer1Latch.complete();
      };
      await callkeep.answerCall(id1);
      await waitFor(answer1Latch.future, label: 'performAnswerCall id1');

      // Report id2. Its Telecom connection is built asynchronously in :callkeep_core and may
      // not exist yet when answerCall is called, so wait for it. Some devices refuse a second
      // call (OEM limits, or MAX_RINGING_CALLS while id1 still counts as ringing); then the
      // rest of the scenario cannot run.
      final err2 = await callkeep.reportNewIncomingCall(id2, kTestHandle2, displayName: 'Frank');
      if (!await secondCallAccepted(id2, err2)) {
        markTestSkipped('device does not support concurrent incoming calls');
        return;
      }

      // Hold id1
      final holdLatch = Completer<void>();
      delegate.onPerformSetHeld = (cid, onHold) {
        if (cid == id1 && onHold && !holdLatch.isCompleted) holdLatch.complete();
      };
      await callkeep.setHeld(id1, onHold: true);
      await waitFor(holdLatch.future, label: 'performSetHeld id1 hold');

      // Answer id2
      final answer2Latch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id2 && !answer2Latch.isCompleted) answer2Latch.complete();
      };
      await callkeep.answerCall(id2);
      await waitFor(answer2Latch.future, label: 'performAnswerCall id2');

      // DTMF on id2 only
      final dtmfLatch = Completer<({String callId, String key})>();
      delegate.onPerformSendDTMF = (cid, key) {
        if (cid == id2 && !dtmfLatch.isCompleted) dtmfLatch.complete((callId: cid, key: key));
      };
      await callkeep.sendDTMF(id2, '7');

      final event = await waitFor(dtmfLatch.future, label: 'performSendDTMF id2');
      expect(event.callId, id2);
      expect(delegate.dtmfEvents.any((e) => e.callId == id1), isFalse, reason: 'held call1 must not get DTMF');

      // Unhold id1
      final unholdLatch = Completer<void>();
      delegate.onPerformSetHeld = (cid, onHold) {
        if (cid == id1 && !onHold && !unholdLatch.isCompleted) unholdLatch.complete();
      };
      await callkeep.setHeld(id1, onHold: false);
      await waitFor(unholdLatch.future, label: 'performSetHeld id1 unhold');

      // Verify hold events for id1: hold(true) then hold(false)
      final id1HoldEvents = delegate.holdEvents.where((e) => e.callId == id1).toList();
      expect(id1HoldEvents.length, greaterThanOrEqualTo(2));
      expect(id1HoldEvents.first.onHold, isTrue);
      expect(id1HoldEvents.last.onHold, isFalse);

      // id2 was answered
      expect(delegate.answerCallIds.contains(id2), isTrue);
    });
  });
}
