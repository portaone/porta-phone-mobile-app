import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/services/services.dart';

import '../../../mocks/fake_app_lifecycle.dart';
import 'call_bloc_harness.dart';

/// What the bloc tells the session's reconnect policy reaches the policy the
/// shell gave it: since the policy left the bloc, this is the only line
/// between the two. The app lifecycle is not on it - the policy follows the
/// app's lifecycle source itself - but every change of whether a call is
/// active is, in front or not, since the policy needs it when the app leaves
/// the front.
class _RecordingReconnect implements SignalingReconnect {
  final calls = <String>[];

  @override
  void notifyForceReconnect() => calls.add('force');

  @override
  void notifyHasActiveCalls({required bool hasActiveCalls}) => calls.add('active=$hasActiveCalls');

  @override
  void notifyNetworkAvailable() => calls.add('network up');

  @override
  void notifyNetworkUnavailable() => calls.add('network down');
}

void _endCall(CallBlocHarness h, String callId) {
  // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
  h.bloc.emit(h.bloc.state.copyWithPopActiveCall(callId));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingReconnect reconnect;
  late CallBlocHarness h;

  CallBlocHarness harness({AppLifecycleState? initial = AppLifecycleState.resumed}) => CallBlocHarness(
    signalingReconnect: reconnect,
    appLifecycle: FakeAppLifecycle(initial: initial),
  );

  setUp(() {
    reconnect = _RecordingReconnect();
    h = harness();
  });
  tearDown(() => h.close());

  test('a call starting and ending in front is told to the policy, with no reconnect asked', () async {
    h.seedEstablishedCall('a');
    await pumpEventQueue();
    _endCall(h, 'a');
    await pumpEventQueue();

    expect(reconnect.calls, ['active=true', 'active=false']);
  });

  test('a call started in front is known to the policy when the app then leaves the front', () async {
    h.seedEstablishedCall('a');
    await pumpEventQueue();
    h.appLifecycle.current = AppLifecycleState.paused;
    await pumpEventQueue();

    expect(reconnect.calls, ['active=true']);
  });

  // A call becoming active asks for a reconnect at once only where signaling
  // is down and the app is out of front, or on the system call screen.
  for (final (initial, connected, expected) in [
    (AppLifecycleState.paused, false, ['active=true', 'force']),
    (AppLifecycleState.inactive, false, ['active=true', 'force']),
    (AppLifecycleState.hidden, false, ['active=true']),
    (AppLifecycleState.paused, true, ['active=true']),
  ]) {
    test('a call becoming active while $initial with signaling ${connected ? 'up' : 'down'} tells $expected', () async {
      await h.close();
      h = harness(initial: initial);
      h.signaling.connected = connected;

      h.seedEstablishedCall('a');
      await pumpEventQueue();

      expect(reconnect.calls, expected);
    });
  }

  /// The bloc and the policy the shell makes, together: what the bloc reports
  /// is enough for the policy to decide with the app lifecycle it follows.
  group('with the session policy', () {
    late CallBlocHarness p;
    tearDown(() => p.close());

    test('a call started in front keeps signaling reconnecting after the app leaves the front', () async {
      p = CallBlocHarness();
      p.seedEstablishedCall('a');
      await pumpEventQueue();
      p.appLifecycle.current = AppLifecycleState.paused;
      p.signaling.connected = false;

      p.signaling.emitLifecycle(
        SignalingConnectionFailed(
          error: Exception('drop'),
          isRepeated: false,
          recommendedReconnectDelay: Duration.zero,
        ),
      );
      await p.settle(() => p.signaling.connects > 0);

      expect(p.signaling.connects, 1, reason: 'a call is active: the background drop is reconnected');
    });
  });
}
