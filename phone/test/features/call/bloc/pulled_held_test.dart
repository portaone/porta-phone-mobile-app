import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'call_bloc_harness.dart';

/// A call pulled from another device of the user while that device held it
/// stays held on the server, which says so only with the direction of its
/// offer after the pull: it receives audio and sends none. The call is then
/// shown held, so the user can resume it, and that hold is not sent - the far
/// end is on hold already. The resume is an ordinary unhold.
void main() {
  late CallBlocHarness h;

  setUp(() {
    h = CallBlocHarness();
    h.seedSignalingReady();
    h.callkeep.relayHeldToDelegate = true;
  });
  tearDown(() => h.close());

  Future<void> established({bool pulled = true, bool held = false}) async {
    h.seedEstablishedCall('a', fromReplaces: pulled ? 'dialog;from-tag=a;to-tag=b' : null, held: held);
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

  Iterable<Request> holdRequests() => h.signaling.requests.where((r) => r is HoldRequest || r is UnholdRequest);

  test('a pulled call whose offer only receives audio is shown held and no hold is sent', () async {
    await established();
    await serverOffer('recvonly');

    expect(h.bloc.state.activeCalls.single.held, isTrue);
    expect(h.callkeep.held, [(callId: 'a', onHold: true)]);
    expect(holdRequests(), isEmpty);
  });

  test('the resume of such a call sends one unhold', () async {
    await established();
    await serverOffer('recvonly');
    expect(h.bloc.state.activeCalls.single.held, isTrue);

    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();

    expect(holdRequests().single, isA<UnholdRequest>());
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('a hold after the resume is sent as any hold', () async {
    await established();
    await serverOffer('recvonly');
    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();

    expect(holdRequests().map((r) => r.runtimeType), [UnholdRequest, HoldRequest]);
    expect(h.bloc.state.activeCalls.single.held, isTrue);
  });

  for (final direction in ['sendrecv', 'sendonly', 'inactive']) {
    test('a pulled call whose offer is $direction stays live', () async {
      await established();
      await serverOffer(direction);

      expect(h.bloc.state.activeCalls.single.held, isFalse);
      expect(h.callkeep.held, isEmpty);
    });
  }

  test('a call that was not pulled stays live on an offer that only receives audio', () async {
    await established(pulled: false);
    await serverOffer('recvonly');

    expect(h.bloc.state.activeCalls.single.held, isFalse);
    expect(h.callkeep.held, isEmpty);
  });

  test('a hold the platform refuses leaves the call live and a later hold is sent', () async {
    await established();
    h.callkeep.holdAnswer = CallkeepCallRequestError.internal;
    await serverOffer('recvonly');

    expect(h.bloc.state.activeCalls.single.held, isFalse);

    h.callkeep.holdAnswer = null;
    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();

    expect(holdRequests().single, isA<HoldRequest>());
    expect(h.bloc.state.activeCalls.single.held, isTrue);
  });
}
