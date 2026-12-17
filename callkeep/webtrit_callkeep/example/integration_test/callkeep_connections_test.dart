import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'helpers/callkeep_test_helpers.dart';

// Poll getConnections until the list contains callId or the timeout expires.
Future<bool> _waitForConnectionInList(
  String callId, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final list = await Callkeep().getConnections();
    if (list.any((c) => c.callId == callId)) return true;
    await Future.delayed(const Duration(milliseconds: 100));
  }
  return false;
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
  // Callkeep.getConnection (Android only)
  // -------------------------------------------------------------------------

  group('Callkeep.getConnection (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('getConnection follows a call: none, ringing, active, holding, gone', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      expect(await Callkeep().getConnection('conn-nonexistent-${nextTestId()}'), isNull);

      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Alice');

      final ringing = await waitForConnection(id);
      expect(ringing, isNotNull);
      expect(ringing!.callId, id);
      expect(ringing.state, CallkeepConnectionState.stateRinging);

      final answerLatch = Completer<void>();
      delegate.onPerformAnswerCall = (cid) {
        if (cid == id && !answerLatch.isCompleted) answerLatch.complete();
      };
      await callkeep.answerCall(id);
      await waitFor(answerLatch.future, label: 'performAnswerCall');

      final active = await waitForConnectionState(id, CallkeepConnectionState.stateActive);
      expect(active, isNotNull);
      expect(active!.state, CallkeepConnectionState.stateActive);

      await callkeep.setHeld(id, onHold: true);

      final holding = await waitForConnectionState(id, CallkeepConnectionState.stateHolding);
      expect(holding, isNotNull);
      expect(holding!.state, CallkeepConnectionState.stateHolding);

      final endLatch = Completer<void>();
      delegate.onPerformEndCall = (cid) {
        if (cid == id && !endLatch.isCompleted) endLatch.complete();
      };
      await callkeep.endCall(id);
      await waitFor(endLatch.future, label: 'performEndCall');

      final ended = await Callkeep().getConnection(id);
      // After endCall, connection is either removed (null) or in disconnected state
      final isGone = ended == null || ended.state == CallkeepConnectionState.stateDisconnected;
      expect(isGone, isTrue);
    });
  });

  // -------------------------------------------------------------------------
  // Callkeep.getConnections (Android only)
  // -------------------------------------------------------------------------

  group('Callkeep.getConnections (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android, () {
    testWidgets('getConnections includes connection after reportNewIncomingCall', (WidgetTester _) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Eve');

      final found = await _waitForConnectionInList(id);
      expect(found, isTrue);
    });
  });

  // -------------------------------------------------------------------------
  // Callkeep.cleanConnections (Android only)
  // -------------------------------------------------------------------------

  group('Callkeep.cleanConnections (Android only)', skip: kIsWeb || defaultTargetPlatform != TargetPlatform.android,
      () {
    testWidgets('cleanConnections completes on empty state and removes an active connection', (
      WidgetTester _,
    ) async {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        markTestSkipped('Android only');
        return;
      }
      await expectLater(Callkeep().cleanConnections(), completes);

      final id = nextTestId();
      await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: 'Hank');
      await waitForConnection(id);

      await Callkeep().cleanConnections();

      // After cleanConnections, connection should be gone or disconnected
      final conn = await Callkeep().getConnection(id);
      final isGone = conn == null || conn.state == CallkeepConnectionState.stateDisconnected;
      expect(isGone, isTrue);
    });
  });
}
