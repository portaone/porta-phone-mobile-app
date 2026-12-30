import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'call_bloc_harness.dart';

/// A blind transfer repeated after the target declined offers the same call id again, and callkeep
/// refuses an id the app ended before presenting it unless the call was offered after that end.
/// The bloc says when: an incoming the socket delivers is offered now; one a handshake lists was
/// offered when the server logged it.
///
/// The server also names each offer, and the bloc passes that name on as it got it: callkeep
/// refuses a push that names an offer the app already reported as ended - the late push of a
/// call that came and ended over the socket.
const _offer = {'type': 'offer', 'sdp': 'v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\nm=audio 9 RTP/AVP 0\r\n'};
const _incoming = IncomingCallEvent(line: 0, callId: 'call', caller: '100', callee: '200', jsep: _offer);

const _loggedAt = 1793278392711;

// Not the time the log entry was stamped with: a session heard live is logged by this device's
// clock, while the event keeps the server's value.
const _offerId = 1793278390000;
const _namedIncoming = IncomingCallEvent(
  line: 0,
  callId: 'call',
  offeredAt: _offerId,
  caller: '100',
  callee: '200',
  jsep: _offer,
);

StateHandshake _ringing([IncomingCallEvent incoming = _incoming]) {
  final buffer = SignalingEventBuffer(now: () => _loggedAt);
  buffer.onEvent(
    SignalingHandshakeReceived(
      handshake: const StateHandshake(
        keepaliveInterval: Duration(seconds: 30),
        timestamp: 1,
        registration: Registration(status: RegistrationStatus.registered),
        lines: [null],
        presenceInfos: [],
        dialogInfos: [],
        guestLine: null,
      ),
    ),
  );
  buffer.onEvent(SignalingProtocolEvent(event: incoming));
  return buffer.snapshot.whereType<SignalingHandshakeReceived>().single.handshake;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an incoming a handshake lists is reported as offered when the server logged it', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emitHandshake(_ringing());
    await pumpEventQueue();

    expect(h.callkeep.incomingReports, [('call', DateTime.fromMillisecondsSinceEpoch(_loggedAt, isUtc: true))]);
  });

  test('an incoming the socket delivers is offered at the clock of its arrival', () async {
    final arrival = DateTime.utc(2026, 10, 29, 12, 30, 15, 123);

    // The bloc listens to the socket inside the zone, so the mapping reads this clock.
    await withClock(Clock.fixed(arrival), () async {
      final h = CallBlocHarness();
      addTearDown(h.close);

      h.signaling.emit(_incoming);
      await pumpEventQueue();

      expect(h.callkeep.incomingReports, [('call', arrival)]);
    });
  });

  // A push registers the call before the socket is up; the offer the next handshake lists is
  // handed to that call and reported once more, answered callIdAlreadyExists. That report says
  // nothing about when the call was offered: the call is already held.
  test('an offer a handshake hands to a push-registered call is reported with no offer time', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    h.bloc.didPresentIncomingCall(const CallkeepHandle.number('100'), null, false, 'call', null);
    await pumpEventQueue();
    expect(h.bloc.state.activeCalls.single.incomingOffer, isNull);

    h.signaling.emitHandshake(_ringing());
    await pumpEventQueue();

    expect(h.callkeep.incomingReports, [('call', null)]);
    expect(h.bloc.state.activeCalls.single.incomingOffer, isNotNull);
  });

  test('an incoming the socket delivers is reported under the name the server gave the offer', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emit(_namedIncoming);
    await pumpEventQueue();

    expect(h.callkeep.incomingOfferIds, [('call', _offerId)]);
  });

  test('an incoming a handshake lists is reported under the name its logged event carries', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emitHandshake(_ringing(_namedIncoming));
    await pumpEventQueue();

    expect(h.callkeep.incomingOfferIds, [('call', _offerId)]);
    expect(h.callkeep.incomingReports, [('call', DateTime.fromMillisecondsSinceEpoch(_loggedAt, isUtc: true))]);
  });

  test('an incoming from a server that does not name its offers is reported with no name', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emit(_incoming);
    await pumpEventQueue();

    expect(h.callkeep.incomingOfferIds, [('call', null)]);
  });

  // The call is held already: the report only joins it, and the name an attempt goes by is the
  // one its first report gave.
  test('an offer a handshake hands to a push-registered call is reported with no name', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    h.bloc.didPresentIncomingCall(const CallkeepHandle.number('100'), null, false, 'call', null);
    await pumpEventQueue();

    h.signaling.emitHandshake(_ringing(_namedIncoming));
    await pumpEventQueue();

    expect(h.callkeep.incomingOfferIds, [('call', null)]);
  });
}
