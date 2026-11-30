import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'call_bloc_harness.dart';

/// An outgoing call the server ends: the message says the service is unavailable only when the
/// server says the phone service never took the call; a bare 408 keeps the call's end silent.

/// Places a call to 200 and lets it go out to the server; its id.
Future<String> _placedOnServer(CallBlocHarness h) async {
  h.seedSignalingReady();
  h.signaling.emitHandshake(
    const StateHandshake(
      keepaliveInterval: Duration(seconds: 30),
      timestamp: 1,
      registration: Registration(status: RegistrationStatus.registered),
      lines: [null, null],
      presenceInfos: [],
      dialogInfos: [],
      guestLine: null,
      conference: null,
    ),
  );
  await h.settle(() => h.bloc.state.isReadyForOutgoingCall);
  h.bloc.add(const CallControlEvent.started(number: '200', video: false));
  await h.settle(() => h.callkeep.starts.isNotEmpty);
  final start = h.callkeep.starts.single;
  h.bloc.performStartCall(start.callId, start.handle, null, false);
  await h.settle(() => h.signaling.requests.whereType<OutgoingCallRequest>().isNotEmpty);
  return start.callId;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CallBlocHarness h;
  tearDown(() => h.close());

  test('a call the service never took says the service is unavailable', () async {
    h = CallBlocHarness(lines: 2);
    final callId = await _placedOnServer(h);
    final line = h.bloc.state.retrieveActiveCall(callId)!.line!;

    h.signaling.emit(
      HangupEvent(line: line, callId: callId, code: 408, reason: 'Request Timeout', serviceUnreachable: true),
    );
    await h.settle(() => h.notifications.isNotEmpty);

    expect(h.notifications.single, isA<CallServiceUnavailableNotification>());
  });

  test('a timeout the server does not mark ends the call without a message', () async {
    h = CallBlocHarness(lines: 2);
    final callId = await _placedOnServer(h);
    final line = h.bloc.state.retrieveActiveCall(callId)!.line!;

    h.signaling.emit(HangupEvent(line: line, callId: callId, code: 408, reason: 'Request Timeout'));
    await h.settle(() => h.bloc.state.retrieveActiveCall(callId) == null);

    expect(h.notifications, isEmpty);
  });

  test('a call the user already hung up ends without a message', () async {
    // The SIP transaction of a call nobody answered outlives the user's hangup by up to half a
    // minute; its end, marked by the server, must not put the message over another screen.
    h = CallBlocHarness(lines: 2);
    final callId = await _placedOnServer(h);
    final line = h.bloc.state.retrieveActiveCall(callId)!.line!;

    unawaited(h.bloc.performEndCall(callId, CallkeepEndedBy.user));
    await pumpEventQueue();
    h.signaling.emit(
      HangupEvent(line: line, callId: callId, code: 408, reason: 'Request Timeout', serviceUnreachable: true),
    );
    await h.settle(() => h.bloc.state.retrieveActiveCall(callId) == null);
    await pumpEventQueue();

    expect(h.notifications, isEmpty);
  });
}
