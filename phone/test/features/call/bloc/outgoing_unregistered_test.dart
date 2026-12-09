import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';

import 'call_bloc_harness.dart';

/// A call placed while the server keeps the account unregistered: the user is
/// told at once why it cannot go out, and nothing is sent for it. The server
/// reports such a state once and then stays silent, so an app that waited for
/// the next state would hold the call screen up for its whole signaling wait.

void _seedRefusedRegistration(
  CallBlocHarness h, {
  required int code,
  required String reason,
  bool serviceUnreachable = false,
}) {
  // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
  h.bloc.emit(
    h.bloc.state.copyWith(
      callServiceState: CallServiceState(
        signalingClientStatus: SignalingClientStatus.connect,
        registration: Registration(
          status: RegistrationStatus.registration_failed,
          code: code,
          reason: reason,
          serviceUnreachable: serviceUnreachable,
        ),
        registrationIsCurrent: true,
      ),
    ),
  );
}

Future<String> _placeCall(CallBlocHarness h) async {
  h.bloc.add(const CallControlEvent.started(number: '200', video: false));
  await h.settle(() => h.callkeep.starts.isNotEmpty);
  final start = h.callkeep.starts.single;
  h.bloc.performStartCall(start.callId, start.handle, null, false);
  await h.settle(() => h.notifications.isNotEmpty && h.callkeep.endCalls.isNotEmpty);
  return start.callId;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CallBlocHarness h;
  tearDown(() => h.close());

  test('a call while the registrar does not answer is refused at once as the service being down', () async {
    h = CallBlocHarness(lines: 2);
    _seedRefusedRegistration(h, code: 408, reason: 'Request Timeout');

    final callId = await _placeCall(h);

    expect(h.notifications.whereType<CallServiceUnavailableNotification>(), hasLength(1));
    expect(h.notifications.whereType<CallWhileUnregisteredNotification>(), isEmpty);
    expect(h.signaling.requests.whereType<OutgoingCallRequest>(), isEmpty);
    // The platform's call is ended too, or it stays dialing on the screen.
    expect(h.callkeep.endCalls, [callId]);
  });

  test('a call while Core has no account data is refused at once as the service being down', () async {
    h = CallBlocHarness(lines: 2);
    // As Core sends it: the report of the Adapter wait always carries the mark.
    _seedRefusedRegistration(h, code: 503, reason: 'Account data unavailable', serviceUnreachable: true);

    await _placeCall(h);

    expect(h.notifications.whereType<CallServiceUnavailableNotification>(), hasLength(1));
    expect(h.signaling.requests.whereType<OutgoingCallRequest>(), isEmpty);
  });

  test('a call under a refusal the app cannot explain keeps the account status advice', () async {
    h = CallBlocHarness(lines: 2);
    _seedRefusedRegistration(h, code: 403, reason: 'Forbidden');

    await _placeCall(h);

    expect(h.notifications.whereType<CallWhileUnregisteredNotification>(), hasLength(1));
    expect(h.notifications.whereType<CallServiceUnavailableNotification>(), isEmpty);
    expect(h.signaling.requests.whereType<OutgoingCallRequest>(), isEmpty);
  });

  test('a failure left from the session before is not taken for the next session\'s', () async {
    // The server was down, the socket dropped and came back, and the user dials before the
    // new session's handshake is in: that handshake decides, not the old failure.
    h = CallBlocHarness(lines: 2);
    _seedRefusedRegistration(h, code: 503, reason: 'No target nodes');
    h.signaling.emitLifecycle(
      SignalingDisconnected(
        code: 1006,
        reason: 'gone',
        knownCode: SignalingDisconnectCode.unmappedError,
        recommendedReconnectDelay: Duration.zero,
      ),
    );
    await h.settle(() => h.bloc.state.callServiceState.signalingClientStatus == SignalingClientStatus.disconnect);
    h.signaling.emitLifecycle(SignalingConnected());
    await h.settle(() => h.bloc.state.callServiceState.signalingClientStatus == SignalingClientStatus.connect);

    h.bloc.add(const CallControlEvent.started(number: '200', video: false));
    await h.settle(() => h.callkeep.starts.isNotEmpty);
    final start = h.callkeep.starts.single;
    h.bloc.performStartCall(start.callId, start.handle, null, false);
    await h.settle(
      () =>
          h.bloc.state.retrieveActiveCall(start.callId)?.processingStatus ==
          CallProcessingStatus.outgoingConnectingToSignaling,
    );

    expect(h.notifications, isEmpty);
    expect(h.callkeep.endCalls, isEmpty);

    // The new session's handshake: the server is back, and the call goes out.
    h.signaling.emitHandshake(
      const StateHandshake(
        keepaliveInterval: Duration(seconds: 30),
        timestamp: 2,
        registration: Registration(status: RegistrationStatus.registered),
        lines: [null, null],
        presenceInfos: [],
        dialogInfos: [],
        guestLine: null,
        conference: null,
      ),
    );
    await h.settle(() => h.signaling.requests.whereType<OutgoingCallRequest>().isNotEmpty);

    expect(h.signaling.requests.whereType<OutgoingCallRequest>().single.callId, start.callId);
    expect(h.notifications, isEmpty);
  });

  test('a refused call placed before the handshake queues no decline for the server', () async {
    // No lines yet: the call waits without a line. Refused, its end comes back from the
    // platform, and nothing about it may be left for the next handshake to send.
    h = CallBlocHarness();
    _seedRefusedRegistration(h, code: 408, reason: 'Request Timeout');

    final callId = await _placeCall(h);
    // Not awaited: an end the bloc queues for a call still waiting is answered only by the next
    // handshake.
    unawaited(h.bloc.performEndCall(callId, CallkeepEndedBy.app));
    await h.settle(() => h.bloc.state.retrieveActiveCall(callId) == null);

    expect(h.terminationQueue.requests, isEmpty);
  });

  group('a registration across a reconnect', () {
    void dropAndReconnect(CallBlocHarness h) {
      h.signaling.emitLifecycle(
        SignalingDisconnected(
          code: 1006,
          reason: 'gone',
          knownCode: SignalingDisconnectCode.unmappedError,
          recommendedReconnectDelay: Duration.zero,
        ),
      );
      h.signaling.emitLifecycle(SignalingConnected());
    }

    StateHandshake handshake(Registration registration) => StateHandshake(
      keepaliveInterval: const Duration(seconds: 30),
      timestamp: 2,
      registration: registration,
      lines: const [null, null],
      presenceInfos: const [],
      dialogInfos: const [],
      guestLine: null,
      conference: null,
    );

    test('a recovery from a failure sends the presence settings again', () async {
      h = CallBlocHarness(lines: 2);
      _seedRefusedRegistration(h, code: 503, reason: 'No target nodes');
      dropAndReconnect(h);
      await h.settle(
        () =>
            h.bloc.state.callServiceState.signalingClientStatus == SignalingClientStatus.connect &&
            !h.bloc.state.callServiceState.registrationIsCurrent,
      );
      // The failure is kept as the last state the server reported, only no longer current.
      expect(h.bloc.state.callServiceState.registration?.status, RegistrationStatus.registration_failed);

      h.signaling.emitHandshake(handshake(const Registration(status: RegistrationStatus.registered)));
      await h.settle(() => h.bloc.state.callServiceState.registration?.status == RegistrationStatus.registered);

      expect(h.presenceSettings.resets, 1);
      expect(h.bloc.state.callServiceState.registrationIsCurrent, isTrue);
    });
  });
}
