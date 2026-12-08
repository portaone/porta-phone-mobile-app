import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'call_bloc_harness.dart';

/// A call pulled from another device of the user while that device held it
/// stays held on the server, which says so only with the direction of its
/// offer after the pull: it receives audio and sends none. Once the server's
/// offers have settled on such an offer the app shows the call held and holds
/// it by its own offer - the microphone inactive in every offer of this side -
/// without asking the gateway to hold it. The resume is the offer that gives
/// the microphone back.
void main() {
  late CallBlocHarness h;
  late ManualOfferDeadline timer;
  late FakePeerConnection peer;

  void start() {
    timer = ManualOfferDeadline();
    h = CallBlocHarness(pullResumeTimer: timer.createTimer);
    h.seedSignalingReady();
    h.callkeep.relayHeldToDelegate = true;
  }

  tearDown(() => h.close());

  Future<void> established({bool pulled = true}) async {
    peer = h.seedEstablishedCall('a', fromReplaces: pulled ? 'dialog;from-tag=a;to-tag=b' : null);
    h.signaling.emit(AcceptedEvent(line: 0, callId: 'a'));
    await pumpEventQueue();
  }

  Future<void> serverOffer(String direction) async {
    h.signaling.emit(
      UpdatingCallEvent(
        line: 0,
        callId: 'a',
        caller: '100',
        callee: '200',
        jsep: {'type': 'offer', 'sdp': 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\na=$direction\r\n'},
      ),
    );
    await pumpEventQueue();
    final update = h.signaling.requests.whereType<UpdateRequest>().last;
    expect(update.jsep['type'], 'answer');
    h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
    await pumpEventQueue();
  }

  Future<void> settled() async {
    timer.pass();
    await pumpEventQueue();
  }

  TransceiverDirection microphone() =>
      peer.fakeTransceivers.firstWhere((t) => t.sender.track?.kind == 'audio').direction;

  bool held() => h.bloc.state.activeCalls.single.held;

  Iterable<Request> holdRequests() => h.signaling.requests.where((r) => r is HoldRequest || r is UnholdRequest);

  Iterable<UpdateRequest> offers() =>
      h.signaling.requests.whereType<UpdateRequest>().where((update) => update.jsep['type'] == 'offer');

  /// The server answers the offer the resume made: the connection's own offer
  /// is not modelled, its accept is.
  Future<void> resumeOfferAnswered() async {
    h.signaling.emit(AcceptedEvent(line: 0, callId: 'a'));
    await pumpEventQueue();
  }

  test('a pulled call is held by its own offer once the offers have settled on one that only receives audio', () async {
    start();
    await established();
    await serverOffer('recvonly');

    expect(h.callkeep.held, isEmpty, reason: 'the server may still be sending its offers');
    expect(microphone(), TransceiverDirection.SendRecv);
    expect(timer.isArmed, isTrue);

    await settled();

    expect(microphone(), TransceiverDirection.Inactive);
    expect(h.callkeep.held, [(callId: 'a', onHold: true)]);
    expect(held(), isTrue);
    expect(holdRequests(), isEmpty, reason: 'the gateway is not asked to hold the call');
    expect(offers(), isEmpty, reason: 'the offer of the pull does not go out');
  });

  test('an offer of this side while it is held keeps the microphone inactive and asks for no audio', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();

    // The offer the connection asks for once the microphone went inactive is
    // made as every offer of the client is; the server asking for one makes
    // it here, where the seeded connection has no renegotiation handler.
    h.signaling.emit(const UpdatingCallEvent(line: 0, callId: 'a', caller: '100', callee: '200'));
    await pumpEventQueue();

    expect(offers(), hasLength(1));
    expect(
      peer.offerConstraints.last?['mandatory']['OfferToReceiveAudio'],
      isFalse,
      reason: 'asked to receive, libwebrtc would add a second, recvonly audio line',
    );
    expect(microphone(), TransceiverDirection.Inactive);
  });

  test('the last offer of the server decides: recvonly holds', () async {
    start();
    await established();
    await serverOffer('sendrecv');
    await serverOffer('recvonly');
    await settled();

    expect(microphone(), TransceiverDirection.Inactive);
    expect(held(), isTrue);
    expect(offers(), isEmpty);
  });

  test('the last offer of the server decides: sendrecv sends the offer of the pull', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await serverOffer('sendrecv');
    await settled();

    expect(microphone(), TransceiverDirection.SendRecv);
    expect(held(), isFalse);
    expect(h.callkeep.held, isEmpty);
    expect(offers(), hasLength(1));
  });

  test('the user resumes it with the offer that gives the microphone back, then an unhold', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();

    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();

    expect(microphone(), TransceiverDirection.SendRecv, reason: 'the next offer takes the far end off hold');
    expect(holdRequests(), isEmpty, reason: 'the unhold waits for that offer to be answered');

    await resumeOfferAnswered();

    expect(holdRequests().map((r) => r.runtimeType), [UnholdRequest]);
    expect(held(), isFalse);
  });

  test('while it is held an offer of the server leaves the microphone inactive', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();

    await serverOffer('sendrecv');
    await settled();

    expect(microphone(), TransceiverDirection.Inactive);
    expect(held(), isTrue);
    expect(offers(), isEmpty, reason: 'the pull has nothing left to do');
  });

  test('a hold asked for before the offer of the resume is answered holds it by its offer again', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();
    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();
    expect(microphone(), TransceiverDirection.SendRecv);

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();

    expect(microphone(), TransceiverDirection.Inactive);
    expect(held(), isTrue);
    expect(holdRequests(), isEmpty, reason: 'a hold of the gateway would cross the re-INVITE of that offer');

    await resumeOfferAnswered();

    expect(holdRequests(), isEmpty, reason: 'the unhold the resume waited for is not wanted any more');
    expect(held(), isTrue);
    expect(microphone(), TransceiverDirection.Inactive);
  });

  test('a hold asked for such a call sends nothing: it is held by its offer already', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();

    expect(holdRequests(), isEmpty);
    expect(held(), isTrue);
  });

  test('an offer that only receives audio after the offer of the pull went out holds the call', () async {
    start();
    await established();
    await settled();
    final offer = offers().single;
    h.signaling.emit(UpdatedEvent(transaction: offer.transaction, line: offer.line, callId: offer.callId));
    await pumpEventQueue();

    await serverOffer('recvonly');
    await settled();

    expect(microphone(), TransceiverDirection.Inactive);
    expect(held(), isTrue);
  });

  test('when the platform will not show the call held, the microphone is given back', () async {
    start();
    h.callkeep.setHeldAnswer = CallkeepCallRequestError.unknown;
    await established();
    await serverOffer('recvonly');
    await settled();

    expect(microphone(), TransceiverDirection.SendRecv);
    expect(held(), isFalse);
    expect(holdRequests(), isEmpty);
  });

  test('a call the user holds while the pull settles is the user\'s: an ordinary hold', () async {
    start();
    await established();
    await serverOffer('recvonly');

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    await settled();

    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest]);
    expect(microphone(), TransceiverDirection.SendRecv);
  });

  for (final direction in ['sendonly', 'inactive']) {
    test('a pulled call whose offer is $direction stays live and nothing is sent', () async {
      start();
      await established();
      await serverOffer(direction);
      await settled();

      expect(held(), isFalse);
      expect(h.callkeep.held, isEmpty);
      expect(microphone(), TransceiverDirection.SendRecv);
      expect(offers(), isEmpty);
    });
  }

  test('a call that was not pulled stays live on an offer that only receives audio', () async {
    start();
    await established(pulled: false);
    await serverOffer('recvonly');
    await settled();

    expect(held(), isFalse);
    expect(h.callkeep.held, isEmpty);
    expect(microphone(), TransceiverDirection.SendRecv);
  });
}
