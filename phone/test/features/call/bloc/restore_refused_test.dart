import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'call_bloc_harness.dart';

/// After a cold restart the app hands the calls the server still has back to the platform. iOS
/// sometimes refuses that start or answer (`invalidAction`, which reaches the app as `internal`).
/// Outside CallKit such a call gets no audio session, so the app ends it the way End does: the far
/// end gets the hangup instead of talking to nobody. On Android a call the platform refuses goes on
/// without the system's call UI, as before.
void main() {
  late CallBlocHarness h;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    h = CallBlocHarness();
  });
  tearDown(() async {
    await h.close();
    debugDefaultTargetPlatformOverride = null;
  });

  StateHandshake handshake(Line line) => StateHandshake(
    keepaliveInterval: const Duration(seconds: 30),
    timestamp: 0,
    registration: const Registration(status: RegistrationStatus.registered),
    lines: [line],
    presenceInfos: const [],
    dialogInfos: const [],
    guestLine: null,
  );

  /// A call this app placed, answered on the server.
  Line outgoing(String callId) => Line(
    callId: callId,
    callLogs: [
      CallEventLog(
        timestamp: 1,
        callEvent: AcceptedEvent(line: 0, callId: callId, callee: '200'),
      ),
    ],
  );

  /// A call this app answered, still up on the server.
  Line incoming(String callId) => Line(
    callId: callId,
    callLogs: [
      CallEventLog(timestamp: 2, callEvent: AcceptedEvent(line: 0, callId: callId)),
      CallEventLog(
        timestamp: 1,
        callEvent: IncomingCallEvent(line: 0, callId: callId, caller: '100', callee: '200'),
      ),
    ],
  );

  Iterable<Request> ends() => h.signaling.requests.where((r) => r is HangupRequest || r is DeclineRequest);

  test('a restored outgoing call iOS refuses to start is hung up and gone', () async {
    h.callkeep.startError = CallkeepCallRequestError.internal;
    // Never in CallKit, so the platform does not know the call it is asked to end.
    h.callkeep.endCallAnswer = CallkeepCallRequestError.unknownCallUuid;

    h.signaling.emitHandshake(handshake(outgoing('a')));
    await pumpEventQueue();

    expect(h.callkeep.startCalls, ['a']);
    expect(h.callkeep.endCalls, ['a']);
    expect(ends().single, isA<HangupRequest>().having((r) => r.callId, 'callId', 'a'));
    expect(h.bloc.state.activeCalls, isEmpty);
    expect(h.peerFactory.created, isEmpty, reason: 'no media is set up for a call that is ended');
  });

  test('a restored incoming call whose answer iOS refuses is hung up and gone', () async {
    h.callkeep.answerError = CallkeepCallRequestError.internal;

    h.signaling.emitHandshake(handshake(incoming('b')));
    await pumpEventQueue();
    expect(h.callkeep.answers, ['b']);
    expect(h.callkeep.endCalls, ['b']);

    // The call rings in CallKit, so CallKit performs the end it was asked for.
    await h.bloc.performEndCall('b', CallkeepEndedBy.app);
    await pumpEventQueue();

    // The server holds the call as answered: a decline would leave the far end in it.
    expect(ends().single, isA<HangupRequest>().having((r) => r.callId, 'callId', 'b'));
    expect(h.bloc.state.activeCalls, isEmpty);
  });

  test('a restored outgoing call CallKit already has goes on', () async {
    h.callkeep.startError = CallkeepCallRequestError.callUuidAlreadyExists;

    h.signaling.emitHandshake(handshake(outgoing('a')));
    await pumpEventQueue();

    expect(h.callkeep.endCalls, isEmpty);
    expect(ends(), isEmpty);
    expect(h.bloc.state.retrieveActiveCall('a'), isNotNull);
    expect(h.peerFactory.created, hasLength(1));
  });

  test('on Android a restored outgoing call the platform refuses goes on', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    h.callkeep.startError = CallkeepCallRequestError.timeout;

    h.signaling.emitHandshake(handshake(outgoing('a')));
    await pumpEventQueue();

    expect(h.callkeep.endCalls, isEmpty);
    expect(ends(), isEmpty);
    expect(h.bloc.state.retrieveActiveCall('a'), isNotNull);
    expect(h.peerFactory.created, hasLength(1));
  });
}
