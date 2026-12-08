import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'call_bloc_harness.dart';

/// A call pulled from another device of the user while that device held it
/// stays held on the server, which says so only with the direction of its
/// offer after the pull: it receives audio and sends none. Once the server's
/// offers have settled on such an offer the app holds the call itself, with
/// an ordinary hold, and the user resumes it with an ordinary unhold, which
/// an offer of the app follows unless the gateway renegotiates this side.
void main() {
  late CallBlocHarness h;
  late ManualOfferDeadline timer;

  setUp(() {
    timer = ManualOfferDeadline();
    h = CallBlocHarness(pullResumeTimer: timer.createTimer);
    h.seedSignalingReady();
    h.callkeep.relayHeldToDelegate = true;
  });
  tearDown(() => h.close());

  Future<void> established({bool pulled = true}) async {
    h.seedEstablishedCall('a', fromReplaces: pulled ? 'dialog;from-tag=a;to-tag=b' : null);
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

  Iterable<Request> holdRequests() => h.signaling.requests.where((r) => r is HoldRequest || r is UnholdRequest);

  Iterable<UpdateRequest> offers() =>
      h.signaling.requests.whereType<UpdateRequest>().where((update) => update.jsep['type'] == 'offer');

  void replyToOffer() {
    final update = offers().last;
    h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
  }

  /// A pulled call the server handed over held, held from here and resumed
  /// by the user.
  Future<void> heldAndResumed() async {
    await established();
    await serverOffer('recvonly');
    await settled();
    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();
  }

  test('a pulled call is held once the offers have settled on one that only receives audio', () async {
    await established();
    await serverOffer('recvonly');

    expect(h.callkeep.held, isEmpty, reason: 'the gateway drops a hold sent between the offers of the server');
    expect(holdRequests(), isEmpty);
    expect(timer.isArmed, isTrue);

    await settled();

    expect(h.callkeep.held, [(callId: 'a', onHold: true)]);
    expect(holdRequests().single, isA<HoldRequest>());
    expect(h.bloc.state.activeCalls.single.held, isTrue);
    expect(offers(), isEmpty);
  });

  test('the last offer of the server decides: recvonly holds', () async {
    await established();
    await serverOffer('sendrecv');
    await serverOffer('recvonly');
    await settled();

    expect(holdRequests().single, isA<HoldRequest>());
    expect(offers(), isEmpty);
  });

  test('the last offer of the server decides: sendrecv sends the offer of the pull', () async {
    await established();
    await serverOffer('recvonly');
    await serverOffer('sendrecv');
    await settled();

    expect(holdRequests(), isEmpty);
    expect(h.callkeep.held, isEmpty);
    expect(offers(), hasLength(1));
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('an offer that only receives audio does not hold a call whose pull has settled', () async {
    await established();
    await serverOffer('sendrecv');
    await settled();
    expect(offers(), hasLength(1));
    replyToOffer();
    await pumpEventQueue();

    await serverOffer('recvonly');
    await settled();

    expect(holdRequests(), isEmpty);
    expect(h.callkeep.held, isEmpty);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('the user resumes it with an ordinary unhold, and an offer of the app follows', () async {
    await heldAndResumed();

    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest, UnholdRequest]);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
    expect(offers(), isEmpty);

    await settled();

    expect(offers(), hasLength(1));
    replyToOffer();
    await pumpEventQueue();
    await settled();
    expect(offers(), hasLength(1));
  });

  test('no offer follows the unhold when the gateway offers sendrecv audio itself', () async {
    await heldAndResumed();
    await serverOffer('sendrecv');
    await settled();

    expect(offers(), isEmpty);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('the offer follows the unhold when the gateway offers the narrowed audio again', () async {
    await heldAndResumed();
    await serverOffer('recvonly');
    await settled();

    expect(offers(), hasLength(1));
    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest, UnholdRequest]);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('a hold and a resume after that are ordinary ones', () async {
    await heldAndResumed();
    await serverOffer('sendrecv');

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();
    await settled();

    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest, UnholdRequest, HoldRequest, UnholdRequest]);
    expect(offers(), isEmpty);
  });

  for (final direction in ['sendonly', 'inactive']) {
    test('a pulled call whose offer is $direction stays live and nothing is sent', () async {
      await established();
      await serverOffer(direction);
      await settled();

      expect(h.bloc.state.activeCalls.single.held, isFalse);
      expect(h.callkeep.held, isEmpty);
      expect(holdRequests(), isEmpty);
      expect(offers(), isEmpty);
    });
  }

  test('a call that was not pulled stays live on an offer that only receives audio', () async {
    await established(pulled: false);
    await serverOffer('recvonly');
    await settled();

    expect(h.bloc.state.activeCalls.single.held, isFalse);
    expect(h.callkeep.held, isEmpty);
    expect(holdRequests(), isEmpty);
  });
}
