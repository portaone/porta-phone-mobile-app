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

  test('the app going to the background and back tells the policy nothing: it follows the app itself', () async {
    h.appLifecycle.current = AppLifecycleState.paused;
    await pumpEventQueue();
    h.appLifecycle.current = AppLifecycleState.resumed;
    await pumpEventQueue();

    expect(reconnect.calls, isEmpty);
    expect(h.bloc.state.currentAppLifecycleState, AppLifecycleState.resumed);
  });

  test('a bloc started while the app is paused asks the policy nothing', () async {
    await h.close();
    h = harness(initial: AppLifecycleState.paused);

    h.bloc.add(const CallStarted());
    await pumpEventQueue();

    expect(reconnect.calls, isEmpty);
    expect(h.bloc.state.currentAppLifecycleState, AppLifecycleState.paused);
  });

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

  test('a call becoming active out of front with signaling down asks for a reconnect at once', () async {
    await h.close();
    h = harness(initial: AppLifecycleState.paused);
    h.signaling.connected = false;

    h.seedEstablishedCall('a');
    await pumpEventQueue();

    expect(reconnect.calls, ['active=true', 'force']);
  });

  test(
    'a call becoming active while inactive (the system call screen) with signaling down asks for a reconnect at once',
    () async {
      await h.close();
      h = harness(initial: AppLifecycleState.inactive);
      h.signaling.connected = false;

      h.seedEstablishedCall('a');
      await pumpEventQueue();

      expect(reconnect.calls, ['active=true', 'force']);
    },
  );

  test('a call becoming active while hidden with signaling down asks for no reconnect', () async {
    await h.close();
    h = harness(initial: AppLifecycleState.hidden);
    h.signaling.connected = false;

    h.seedEstablishedCall('a');
    await pumpEventQueue();

    expect(reconnect.calls, ['active=true']);
  });

  test('a call becoming active out of front with signaling up asks for no reconnect', () async {
    await h.close();
    h = harness(initial: AppLifecycleState.paused);

    h.seedEstablishedCall('a');
    await pumpEventQueue();
    _endCall(h, 'a');
    await pumpEventQueue();

    expect(reconnect.calls, ['active=true', 'active=false']);
  });

  test('the bloc closing leaves the policy alone: the shell owns it', () async {
    await h.close();

    expect(reconnect.calls, isEmpty);
  });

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

    test('without a call the background drop is not reconnected', () async {
      p = CallBlocHarness();
      p.appLifecycle.current = AppLifecycleState.paused;
      p.signaling.connected = false;

      p.signaling.emitLifecycle(
        SignalingConnectionFailed(
          error: Exception('drop'),
          isRepeated: false,
          recommendedReconnectDelay: Duration.zero,
        ),
      );
      await pumpEventQueue();
      await Future<void>.delayed(Duration.zero);

      expect(p.signaling.connects, 0);
    });

    // The connection is kept, as for an app put in the background without a
    // call.
    test('a call ending while the app is out of front keeps the connection', () async {
      p = CallBlocHarness();
      p.seedEstablishedCall('a');
      await pumpEventQueue();
      p.appLifecycle.current = AppLifecycleState.paused;
      await pumpEventQueue();
      expect(p.signaling.disconnects, 0);

      _endCall(p, 'a');
      await pumpEventQueue();

      expect(p.signaling.disconnects, 0);
    });

    test('a bloc started while the app is paused leaves the policy out of front', () async {
      p = CallBlocHarness(appLifecycle: FakeAppLifecycle(initial: AppLifecycleState.paused));
      p.bloc.add(const CallStarted());
      await pumpEventQueue();
      p.signaling.connected = false;

      p.signaling.emitLifecycle(
        SignalingConnectionFailed(
          error: Exception('drop'),
          isRepeated: false,
          recommendedReconnectDelay: Duration.zero,
        ),
      );
      await pumpEventQueue();
      await Future<void>.delayed(Duration.zero);

      expect(p.signaling.connects, 0, reason: 'never in front, no call: nothing to reconnect for');
    });
  });
}
