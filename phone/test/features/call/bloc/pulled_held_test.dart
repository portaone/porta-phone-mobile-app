import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'call_bloc_harness.dart';

/// A call pulled from another device of the user while that device held it
/// stays held on the server, which says so only with the direction of its
/// offer after the pull: it receives audio and sends none. The app then holds
/// the call itself, with an ordinary hold, so the call is shown held, the
/// gateway holds it too, and the user resumes it with an ordinary unhold.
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

  Iterable<Request> holdRequests() => h.signaling.requests.where((r) => r is HoldRequest || r is UnholdRequest);

  Iterable<UpdateRequest> offers() =>
      h.signaling.requests.whereType<UpdateRequest>().where((update) => update.jsep['type'] == 'offer');

  test('a pulled call whose offer only receives audio is held through the platform, with one hold', () async {
    await established();
    await serverOffer('recvonly');

    expect(h.callkeep.held, [(callId: 'a', onHold: true)]);
    expect(holdRequests().single, isA<HoldRequest>());
    expect(h.bloc.state.activeCalls.single.held, isTrue);
  });

  test('no offer of its own takes such a call off hold', () async {
    await established();
    await serverOffer('recvonly');

    timer.pass();
    await pumpEventQueue();

    expect(offers(), isEmpty);
    expect(h.bloc.state.activeCalls.single.held, isTrue);
  });

  test('the user resumes it with an ordinary unhold', () async {
    await established();
    await serverOffer('recvonly');

    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();

    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest, UnholdRequest]);
    expect(offers(), isEmpty);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  test('an offer of that kind after the resume does not hold the call again', () async {
    await established();
    await serverOffer('recvonly');
    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();

    await serverOffer('recvonly');

    expect(holdRequests().map((r) => r.runtimeType), [HoldRequest, UnholdRequest]);
    expect(h.bloc.state.activeCalls.single.held, isFalse);
  });

  for (final direction in ['sendrecv', 'sendonly', 'inactive']) {
    test('a pulled call whose offer is $direction stays live', () async {
      await established();
      await serverOffer(direction);

      expect(h.bloc.state.activeCalls.single.held, isFalse);
      expect(h.callkeep.held, isEmpty);
      expect(holdRequests(), isEmpty);
    });
  }

  test('a call that was not pulled stays live on an offer that only receives audio', () async {
    await established(pulled: false);
    await serverOffer('recvonly');

    expect(h.bloc.state.activeCalls.single.held, isFalse);
    expect(h.callkeep.held, isEmpty);
    expect(holdRequests(), isEmpty);
  });
}
