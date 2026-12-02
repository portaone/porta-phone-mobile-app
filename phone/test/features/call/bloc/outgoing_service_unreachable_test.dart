import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'call_bloc_harness.dart';

/// An outgoing call the server ends with the mark that the phone service never took it: the bloc
/// hands the mark to the call error reporter with the call it held, and the reporter decides what
/// the user is told (call_error_reporter_test.dart).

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

  test('a call the service never took goes to the reporter with the mark', () async {
    h = CallBlocHarness(lines: 2);
    final callId = await _placedOnServer(h);
    final line = h.bloc.state.retrieveActiveCall(callId)!.line!;

    h.signaling.emit(
      HangupEvent(line: line, callId: callId, code: 408, reason: 'Request Timeout', serviceUnreachable: true),
    );
    await h.settle(() => h.errors.errors.whereType<CallHangup>().isNotEmpty);

    final hangup = h.errors.errors.whereType<CallHangup>().single;
    expect(hangup.serviceUnreachable, isTrue);
    expect(hangup.call?.callId, callId);
    expect(hangup.call?.hungUpTime, isNull);
  });

  test('a timeout the server does not mark goes without it', () async {
    h = CallBlocHarness(lines: 2);
    final callId = await _placedOnServer(h);
    final line = h.bloc.state.retrieveActiveCall(callId)!.line!;

    h.signaling.emit(HangupEvent(line: line, callId: callId, code: 408, reason: 'Request Timeout'));
    await h.settle(() => h.errors.errors.whereType<CallHangup>().isNotEmpty);

    expect(h.errors.errors.whereType<CallHangup>().single.serviceUnreachable, isFalse);
  });

  test('a call the user already hung up goes with its hang-up time', () async {
    // The SIP transaction of a call nobody answered outlives the user's hangup by up to half a
    // minute; the reporter must see that the user ended it, so the message does not appear over
    // another screen.
    h = CallBlocHarness(lines: 2);
    final callId = await _placedOnServer(h);
    final line = h.bloc.state.retrieveActiveCall(callId)!.line!;

    unawaited(h.bloc.performEndCall(callId, CallkeepEndedBy.user));
    await pumpEventQueue();
    h.signaling.emit(
      HangupEvent(line: line, callId: callId, code: 408, reason: 'Request Timeout', serviceUnreachable: true),
    );
    await h.settle(() => h.errors.errors.whereType<CallHangup>().isNotEmpty);

    final hangup = h.errors.errors.whereType<CallHangup>().single;
    expect(hangup.serviceUnreachable, isTrue);
    expect(hangup.call == null || hangup.call!.hungUpTime != null, isTrue);
  });
}
