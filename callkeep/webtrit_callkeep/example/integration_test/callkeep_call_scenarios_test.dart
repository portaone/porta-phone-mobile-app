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

  // Answering itself is covered by the answer-then-hang-up case below, by the state machine
  // file and, for the broadcast-lag race and video calls, by the foreground service file.

  // -------------------------------------------------------------------------
  // Use case: incoming call declined before answer
  //
  // Matches CallBloc flow:
  //   incomingFromOffer -> user declines -> performEndCall -> disconnecting
  //
  // The bloc sends a SIP BYE/decline via performEndCall. The callkeep layer
  // must route this to the delegate before tearing down any resources.
  // -------------------------------------------------------------------------

  group('incoming call declined before answer', () {
    // The app ends by default; the user when told. This is the only end-to-end check of
    // endedBy through Telecom. One test per value: a second ringing call right after the first
    // in the same test can be refused by Telecom (see kTelecomRingingRelease).
    for (final endedBy in [null, CallkeepEndedBy.user]) {
      testWidgets(
          'endCall on a ringing call fires performEndCall once, not performAnswerCall, ended by '
          '${(endedBy ?? CallkeepEndedBy.app).name}', (WidgetTester _) async {
        delegate.onPerformAnswerCall = (_) => fail('performAnswerCall must not fire on decline');

        final id = nextTestId();
        await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Charlie');

        final latch = Completer<String>();
        delegate.onPerformEndCall = (cid) {
          if (cid == id && !latch.isCompleted) latch.complete(cid);
        };

        if (endedBy == null) {
          await callkeep.endCall(id);
        } else {
          await callkeep.endCall(id, endedBy: endedBy);
        }

        final ended = await waitFor(latch.future, label: 'performEndCall on decline');
        expect(ended, id);
        expect(delegate.endCallIds.where((c) => c == id).length, 1);
        expect(delegate.endedByOf[id], endedBy ?? CallkeepEndedBy.app);
        expect(delegate.answerCallIds.where((c) => c == id), isEmpty);
      });
    }
  });

  // -------------------------------------------------------------------------
  // Use case: incoming call answered then hung up
  //
  // Matches CallBloc flow:
  //   connected -> user taps end -> performEndCall -> disconnecting -> removed
  // -------------------------------------------------------------------------

  group('incoming call answered then hung up', () {
    testWidgets('answer then endCall fires performEndCall after performAnswerCall', (WidgetTester _) async {
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Eve');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      final endLatch = Completer<String>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete(cid);
      };
      await callkeep.endCall(id);

      final ended = await waitFor(endLatch.future, label: 'performEndCall after answer');
      expect(ended, id);
      expect(delegate.answerCallIds.where((c) => c == id).length, 1);
      expect(delegate.endCallIds.where((c) => c == id).length, 1);
    });
  });

  // -------------------------------------------------------------------------
  // Use case: DTMF tones
  //
  // Matches CallBloc flow:
  //   connected -> CallControlEvent.sentDTMF(key) -> performSendDTMF(key)
  //   -> sent to remote via SIP INFO or RTP DTMF
  //
  // Hold and mute on an answered call are covered by the state machine file.
  // -------------------------------------------------------------------------

  group('DTMF tones', () {
    testWidgets('every DTMF key is delivered in order', (WidgetTester _) async {
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Paul');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      const keys = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '#', 'A', 'B', 'C', 'D'];
      final receivedKeys = <String>[];
      final allDone = Completer<void>();
      delegate.onPerformSendDTMF = (cid, key) {
        if (cid == id) {
          receivedKeys.add(key);
          if (receivedKeys.length == keys.length && !allDone.isCompleted) allDone.complete();
        }
      };

      for (final key in keys) {
        await callkeep.sendDTMF(id, key);
      }

      await waitFor(allDone.future, label: 'all DTMF events');
      expect(receivedKeys, equals(keys));
    });
  });

  // -------------------------------------------------------------------------
  // Use case: outgoing call lifecycle (Android only)
  //
  // Matches CallBloc flow:
  //   CallControlEvent.started -> outgoingCreated -> outgoingInitializingMedia
  //   -> outgoingOfferPreparing -> outgoingOfferSent -> outgoingRinging
  //   -> connected -> endCall -> disconnecting
  //
  // On Android, startCall triggers the system dialer via TelecomManager which
  // calls back performStartCall. After that, the app progresses the call via
  // reportConnectingOutgoingCall / reportConnectedOutgoingCall.
  // -------------------------------------------------------------------------

  group('outgoing call lifecycle (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('outgoing call endCall before answer fires performEndCall', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }

      globalTearDownNeeded = false;
      final id = nextTestId();

      final startLatch = Completer<void>();
      delegate.onPerformStartCall = (cid) {
        if (cid == id && !startLatch.isCompleted) startLatch.complete();
      };

      await callkeep.startCall(id, kTestHandle1, displayNameOrContactIdentifier: 'Tina');
      await waitFor(startLatch.future, label: 'performStartCall');

      // User cancels before remote answers - matches CallControlEvent.ended
      // while call is in outgoingRinging state
      final endLatch = Completer<String>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete(cid);
      };
      await callkeep.endCall(id);

      final ended = await waitFor(endLatch.future, label: 'performEndCall before answer');
      expect(ended, id);
      await callkeep.tearDown();
    });

    testWidgets('full outgoing sequence: start + connect + hold + DTMF + unhold + end', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      globalTearDownNeeded = false;
      final id = nextTestId();

      final startLatch = Completer<String>();
      delegate.onPerformStartCall = (cid) {
        if (cid == id && !startLatch.isCompleted) startLatch.complete(cid);
      };
      final err = await callkeep.startCall(id, kTestHandle1, displayNameOrContactIdentifier: 'Rose');
      expect(err, isNull, reason: 'startCall must succeed');
      final started = await waitFor(startLatch.future, label: 'performStartCall');
      expect(started, id);

      // Progress outgoing call state - matches outgoingRinging -> connected in CallBloc
      await callkeep.reportConnectingOutgoingCall(id);
      await callkeep.reportConnectedOutgoingCall(id);

      // Hold
      final holdLatch = Completer<void>();
      delegate.onPerformSetHeld = (cid, onHold) {
        if (cid == id && onHold && !holdLatch.isCompleted) holdLatch.complete();
      };
      await callkeep.setHeld(id, onHold: true);
      await waitFor(holdLatch.future, label: 'performSetHeld(true) outgoing');

      // DTMF
      final dtmfLatch = Completer<String>();
      delegate.onPerformSendDTMF = (cid, key) {
        if (cid == id && !dtmfLatch.isCompleted) dtmfLatch.complete(key);
      };
      await callkeep.sendDTMF(id, '9');
      await waitFor(dtmfLatch.future, label: 'performSendDTMF outgoing');

      // Unhold
      final unholdLatch = Completer<void>();
      delegate.onPerformSetHeld = (cid, onHold) {
        if (cid == id && !onHold && !unholdLatch.isCompleted) unholdLatch.complete();
      };
      await callkeep.setHeld(id, onHold: false);
      await waitFor(unholdLatch.future, label: 'performSetHeld(false) outgoing');

      // End
      final endLatch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete();
      };
      await callkeep.endCall(id);
      await waitFor(endLatch.future, label: 'performEndCall outgoing full');
      await callkeep.tearDown();
    });

    testWidgets('startCall variants: video, generic sip handle, proximity', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      globalTearDownNeeded = false;

      // Video and a generic `sip:` handle (Telecom URI scheme) must start like a plain call.
      final variants = [
        (handle: kTestHandle1, name: 'Pat', video: true),
        (handle: const CallkeepHandle.generic('sip:user@domain.com'), name: 'Uma', video: false),
      ];
      for (final variant in variants) {
        final id = nextTestId();

        final latch = Completer<String>();
        delegate.onPerformStartCall = (cid) {
          if (cid == id && !latch.isCompleted) latch.complete(cid);
        };

        final err = await callkeep.startCall(
          id,
          variant.handle,
          displayNameOrContactIdentifier: variant.name,
          hasVideo: variant.video,
        );
        expect(err, isNull, reason: 'startCall ${variant.name} must succeed');

        final started = await waitFor(latch.future, label: 'performStartCall ${variant.name}');
        expect(started, id);

        final endLatch = Completer<void>();
        delegate.onPerformEndCall = (cid) {
          if (cid == id && !endLatch.isCompleted) endLatch.complete();
        };
        await callkeep.endCall(id);
        await waitFor(endLatch.future, label: 'performEndCall ${variant.name}');
      }

      // proximityEnabled: only that startCall completes; its end is not awaited strictly.
      final id = nextTestId();
      await expectLater(
        callkeep.startCall(id, kTestHandle1, displayNameOrContactIdentifier: 'Quinn', proximityEnabled: true),
        completes,
      );

      final endLatch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete();
      };
      await callkeep.endCall(id);
      try {
        await waitFor(endLatch.future, label: 'performEndCall');
      } catch (_) {}
      await callkeep.tearDown();
    });
  });

  // -------------------------------------------------------------------------
  // Use case: two simultaneous calls
  //
  // Holding one call and answering another is covered by the two-call hold swap in the
  // state machine file.
  // -------------------------------------------------------------------------

  group('two simultaneous calls', () {
    testWidgets('both calls are ended independently', (WidgetTester _) async {
      final id1 = nextTestId();
      final id2 = nextTestId();

      final err1 = await callkeep.reportNewIncomingCall(id1, kTestHandle1, displayName: 'Wendy');
      final err2 = await callkeep.reportNewIncomingCall(id2, kTestHandle2, displayName: 'Xavier');

      // On devices that do not support concurrent self-managed calls (standard
      // Android 11+, Huawei, other OEMs), the second call is rejected by Telecom
      // and never confirmed to Flutter, so performEndCall will only fire for the
      // accepted calls.
      final expectedIds = <String>{};
      if (err1 == null) expectedIds.add(id1);
      if (err2 == null) expectedIds.add(id2);

      if (expectedIds.isEmpty) {
        markTestSkipped('device rejected all incoming calls');
        return;
      }

      final endedIds = <String>[];
      final allEnded = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (expectedIds.contains(cid) && !endedIds.contains(cid)) {
          endedIds.add(cid);
          if (endedIds.length == expectedIds.length && !allEnded.isCompleted) allEnded.complete();
        }
      };

      await callkeep.endCall(id1);
      await callkeep.endCall(id2);

      await waitFor(allEnded.future, label: 'both performEndCall');
      expect(endedIds, containsAll(expectedIds.toList()));
    });
  });

  // -------------------------------------------------------------------------
  // Use case: reportUpdateCall (display name resolution, handle and flags)
  //
  // Matches CallBloc flow:
  //   incoming push -> contact resolver fetches display name ->
  //   reportUpdateCall(callId, displayName: resolved) to update the native UI
  // -------------------------------------------------------------------------

  group('reportUpdateCall', () {
    testWidgets('reportUpdateCall completes for each field alone and for all at once', (WidgetTester _) async {
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Unknown');

      // The name the call was reported with
      await expectLater(callkeep.reportUpdateCall(id, displayName: 'Unknown'), completes);
      // Simulates ContactNameResolver completing and updating the call UI
      await expectLater(callkeep.reportUpdateCall(id, displayName: 'Yara Smith'), completes);
      await expectLater(callkeep.reportUpdateCall(id, hasVideo: true), completes);
      await expectLater(
        callkeep.reportUpdateCall(id, handle: const CallkeepHandle.number('380000000099')),
        completes,
      );
      await expectLater(callkeep.reportUpdateCall(id, proximityEnabled: true), completes);
      await expectLater(
        callkeep.reportUpdateCall(
          id,
          handle: const CallkeepHandle.number('380000000088'),
          displayName: 'Oscar Updated',
          hasVideo: true,
          proximityEnabled: true,
        ),
        completes,
      );
    });
  });

  // -------------------------------------------------------------------------
  // Use case: tearDown while calls active (cleanup on signaling disconnect)
  //
  // Matches CallBloc flow:
  //   network lost / signaling disconnect -> _ResetStateEvent.completeCalls()
  //   -> tearDown -> performEndCall for each active call
  // -------------------------------------------------------------------------

  group('tearDown with active calls (signaling disconnect scenario)', () {
    testWidgets('tearDown fires performEndCall for an unanswered incoming call', (WidgetTester _) async {
      globalTearDownNeeded = false;
      // The call must ring for tearDown to end it, whatever the previous test left in Telecom.
      final id = await reportRingingCall(callkeep, displayName: 'Anna');

      final latch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !latch.isCompleted) latch.complete();
      };

      await callkeep.tearDown();
      await waitFor(latch.future, label: 'performEndCall on tearDown');

      expect(delegate.endCallIds.where((c) => c == id).length, 1);
    });

    testWidgets('tearDown fires performEndCall exactly once for an answered call', (WidgetTester _) async {
      // Regression (Android): with the stale-pending bug, tearDown fired performEndCall
      // twice - once from tracker.getAll() and once from drainUnconnectedPendingCallIds()
      // when the call was still in pendingCallIds.
      globalTearDownNeeded = false;
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Bruno');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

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
        reason: 'tearDown must fire performEndCall exactly once, not twice',
      );
    });
  });

  // -------------------------------------------------------------------------
  // Use case: call operations on unknown callId do not crash
  //
  // Matches CallBloc defensive check:
  //   if (state.retrieveActiveCall(callId) == null) return;
  //
  // The callkeep layer must not crash or fire spurious callbacks when asked
  // to operate on a call that was already ended or never existed.
  //
  // Platform notes:
  // - answerCall on a never-registered ID returns a non-null error.
  // - endCall / setHeld / setMuted on a never-registered ID return null on
  //   Android (the platform silently ignores unknown IDs for these operations).
  //   The important invariant is that no exception is thrown and no spurious
  //   delegate callbacks fire.
  // -------------------------------------------------------------------------

  group('operations on unknown or already-ended callId', () {
    testWidgets('operations on a nonexistent id: answerCall returns an error, the rest complete', (
      WidgetTester _,
    ) async {
      await expectLater(callkeep.endCall('nonexistent-${nextTestId()}'), completes);
      expect(await callkeep.answerCall('nonexistent-${nextTestId()}'), isNotNull);
      await expectLater(callkeep.setHeld('nonexistent-${nextTestId()}', onHold: true), completes);
      await expectLater(callkeep.setMuted('nonexistent-${nextTestId()}', muted: true), completes);
    });

    testWidgets('endCall after call already ended returns an error and the delegate fires once', (
      WidgetTester _,
    ) async {
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Clara');

      final latch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !latch.isCompleted) latch.complete();
      };
      await callkeep.endCall(id);
      await waitFor(latch.future, label: 'first performEndCall');

      final secondErr = await callkeep.endCall(id);
      expect(secondErr, isNotNull);
      expect(delegate.endCallIds.where((c) => c == id).length, 1);
    });

    testWidgets('answerCall on a call already ended via endCall returns error', (WidgetTester _) async {
      // Mirrors CallBloc defensive check: state.retrieveActiveCall returns null
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Dora');

      final endLatch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete();
      };
      await callkeep.endCall(id);
      await waitFor(endLatch.future, label: 'performEndCall');

      final err = await callkeep.answerCall(id);
      expect(err, isNotNull);
    });
  });

  // -------------------------------------------------------------------------
  // Use case: remote end (reportEndCall) and operations after it
  //
  // Matches CallBloc flow:
  //   connected -> remote sends BYE -> _CallSignalingEventHangup ->
  //   reportEndCall -> disconnecting -> removed
  //
  // Every reason on a ringing call is covered by the reportendcall_reasons file.
  // -------------------------------------------------------------------------

  group('operations after reportEndCall', () {
    testWidgets('reportEndCall(remoteEnded) after answer, then endCall, setHeld and setMuted complete safely', (
      WidgetTester _,
    ) async {
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Ellis');

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      // Simulate server BYE received: app informs native layer
      await expectLater(callkeep.reportEndCall(id, 'Ellis', CallkeepEndCallReason.remoteEnded), completes);
      await waitForConnectionGone(id);

      final err = await callkeep.endCall(id);
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        expect(
          err == null || err == CallkeepCallRequestError.unknownCallUuid,
          isTrue,
          reason: 'endCall after reportEndCall must return unknownCallUuid or null, not throw',
        );
      }
      await expectLater(callkeep.setHeld(id, onHold: true), completes);
      await expectLater(callkeep.setMuted(id, muted: true), completes);
    });
  });

  // -------------------------------------------------------------------------
  // reportNewIncomingCall without displayName
  // -------------------------------------------------------------------------

  group('reportNewIncomingCall with no displayName', () {
    // One test per call: a second ringing call right after the first in the same test can be
    // refused by Telecom (see kTelecomRingingRelease).
    for (final hasVideo in [false, true]) {
      testWidgets('reportNewIncomingCall with displayName omitted does not return error, hasVideo: $hasVideo', (
        WidgetTester _,
      ) async {
        final id = nextTestId();
        final err = await callkeep.reportNewIncomingCall(id, kTestHandle1, hasVideo: hasVideo);
        expect(err, isNull);
      });
    }
  });

  // -------------------------------------------------------------------------
  // Handle type diversity (Android only)
  // -------------------------------------------------------------------------

  group('handle type diversity (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    // One test per handle, for the reason given at the displayName tests above.
    for (final handle in const [CallkeepHandle.generic('generic-user-id'), CallkeepHandle.email('test@example.com')]) {
      testWidgets('reportNewIncomingCall with a ${handle.type.name} handle reports without error',
          (WidgetTester _) async {
        if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
          markTestSkipped('Android only');
          return;
        }
        final id = nextTestId();
        final err = await callkeep.reportNewIncomingCall(id, handle, displayName: 'Steve');
        expect(err, isNull);
      });
    }
  });
}
