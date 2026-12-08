import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/models/models.dart';

import 'call_bloc_harness.dart';

/// A call pulled from another device of the user while that device held it
/// stays held on the server, which says so only with the direction of its
/// offer after the pull: it receives audio and sends none. Where the gateway
/// can resume such a call, the app holds it itself once the server's offers
/// have settled on such an offer, with an ordinary hold the gateway confirms,
/// and the user resumes it with an ordinary unhold. Elsewhere a hold could not
/// be undone, and the app resumes the call with the offer of the pull.
void main() {
  late CallBlocHarness h;
  late ManualOfferDeadline timer;

  void start({bool gatewayResumes = true}) {
    timer = ManualOfferDeadline();
    h = CallBlocHarness(
      pullResumeTimer: timer.createTimer,
      pullHoldConfirmWait: const Duration(milliseconds: 20),
      capabilities: CallCapabilitiesConfig(isHoldAfterPullEnabled: gatewayResumes),
    );
    h.seedSignalingReady();
    h.callkeep.relayHeldToDelegate = true;
  }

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

  Iterable<HoldRequest> holds() => h.signaling.requests.whereType<HoldRequest>();

  Iterable<Request> holdRequests() => h.signaling.requests.where((r) => r is HoldRequest || r is UnholdRequest);

  Iterable<UpdateRequest> offers() =>
      h.signaling.requests.whereType<UpdateRequest>().where((update) => update.jsep['type'] == 'offer');

  /// The gateway says it took the last hold it was sent.
  Future<void> gatewayHolds() async {
    final hold = holds().last;
    h.signaling.emit(HoldingEvent(transaction: hold.transaction, line: hold.line, callId: hold.callId));
    await pumpEventQueue();
  }

  /// Longer than every wait for the gateway's word on a hold.
  Future<void> gatewaySilent() async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await pumpEventQueue();
  }

  test('a pulled call is held once the offers have settled on one that only receives audio', () async {
    start();
    await established();
    await serverOffer('recvonly');

    expect(h.callkeep.held, isEmpty, reason: 'the gateway drops a hold sent between the offers of the server');
    expect(holdRequests(), isEmpty);
    expect(timer.isArmed, isTrue);

    await settled();

    expect(h.callkeep.held, [(callId: 'a', onHold: true)]);
    expect(holdRequests().single, isA<HoldRequest>());
    expect(h.bloc.state.activeCalls.single.held, isFalse, reason: 'the gateway has not said it took the hold');

    await gatewayHolds();

    expect(h.bloc.state.activeCalls.single.held, isTrue);
    expect(holdRequests(), hasLength(1));
    expect(offers(), isEmpty);
  });

  test('where the gateway cannot resume a held call the offer of the pull resumes it: no hold', () async {
    start(gatewayResumes: false);
    await established();
    await serverOffer('recvonly');

    expect(offers(), isEmpty, reason: 'the offer waits for the offers of the server to settle');
    expect(timer.isArmed, isTrue);

    await settled();

    expect(offers(), hasLength(1));
    expect(h.callkeep.held, isEmpty);
    expect(holdRequests(), isEmpty);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('the last offer of the server decides: recvonly holds', () async {
    start();
    await established();
    await serverOffer('sendrecv');
    await serverOffer('recvonly');
    await settled();

    expect(holdRequests().single, isA<HoldRequest>());
    expect(offers(), isEmpty);
  });

  test('the last offer of the server decides: sendrecv sends the offer of the pull', () async {
    start();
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
    start();
    await established();
    await serverOffer('sendrecv');
    await settled();
    expect(offers(), hasLength(1));
    final update = offers().last;
    h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
    await pumpEventQueue();

    await serverOffer('recvonly');
    await settled();

    expect(holdRequests(), isEmpty);
    expect(h.callkeep.held, isEmpty);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('a hold the gateway did not take is sent again until it says it holds', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();
    expect(holds(), hasLength(1));

    await Future<void>.delayed(const Duration(milliseconds: 30));
    await pumpEventQueue();

    expect(holds(), hasLength(2));
    expect(holds().first.transaction, isNot(holds().last.transaction));
    expect(h.bloc.state.activeCalls.single.held, isFalse);

    await gatewayHolds();

    expect(h.bloc.state.activeCalls.single.held, isTrue);
    await gatewaySilent();
    expect(holds(), hasLength(2));
  });

  test('a hold the gateway never takes is given back: the call is shown live', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();
    await gatewaySilent();

    expect(holds(), hasLength(3));
    expect(h.callkeep.held, [(callId: 'a', onHold: true), (callId: 'a', onHold: false)]);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
    expect(h.bloc.state.activeCalls, hasLength(1));
    expect(offers(), isEmpty);
  });

  test('the user resumes it with an ordinary unhold and nothing after it', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();
    await gatewayHolds();

    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();
    await settled();

    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest, UnholdRequest]);
    expect(offers(), isEmpty);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('an offer of that kind after the resume does not hold the call again', () async {
    start();
    await established();
    await serverOffer('recvonly');
    await settled();
    await gatewayHolds();
    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();

    await serverOffer('recvonly');
    await settled();

    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest, UnholdRequest]);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('a call the user holds while the pull settles is the user\'s: an ordinary hold, no second one', () async {
    start();
    await established();
    await serverOffer('recvonly');

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    await settled();
    await gatewaySilent();

    expect(holds(), hasLength(1));
    expect(h.bloc.state.activeCalls.single.held, isTrue);
  });

  for (final gatewayResumes in [true, false]) {
    for (final direction in ['sendonly', 'inactive']) {
      final gateway = gatewayResumes ? 'can' : 'cannot';
      test('a pulled call whose offer is $direction stays live and nothing is sent '
          '(a gateway that $gateway resume a held call)', () async {
        start(gatewayResumes: gatewayResumes);
        await established();
        await serverOffer(direction);
        await settled();

        expect(h.bloc.state.activeCalls.single.held, isFalse);
        expect(h.callkeep.held, isEmpty);
        expect(holdRequests(), isEmpty);
        expect(offers(), isEmpty);
      });
    }
  }

  test('a call that was not pulled stays live on an offer that only receives audio', () async {
    start();
    await established(pulled: false);
    await serverOffer('recvonly');
    await settled();

    expect(h.bloc.state.activeCalls.single.held, isFalse);
    expect(h.callkeep.held, isEmpty);
    expect(holdRequests(), isEmpty);
  });
}
