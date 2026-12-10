import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'call_bloc_harness.dart';

/// The gateway drops a hold or an unhold that crosses a re-INVITE without a
/// word: the call is shown held while the far end still hears it. A hold
/// waits until the call has no exchange of offers in flight, and a pulled
/// call keeps its controls locked until the server's re-INVITEs after the
/// pull have settled.
void main() {
  late CallBlocHarness h;
  late List<_LockTimer> lockTimers;

  void start({Duration? holdNegotiationWait}) {
    lockTimers = [];
    h = CallBlocHarness(
      holdNegotiationWait: holdNegotiationWait,
      pullResumeTimer: ManualOfferDeadline().createTimer,
      pullLockTimer: (duration, callback) {
        final timer = _LockTimer(duration, callback);
        lockTimers.add(timer);
        return timer;
      },
    );
    h.seedSignalingReady();
  }

  tearDown(() => h.close());

  Iterable<HoldRequest> holds() => h.signaling.requests.whereType<HoldRequest>();

  Iterable<Request> holdsAndUnholds() => h.signaling.requests.where((r) => r is HoldRequest || r is UnholdRequest);

  Future<void> pulledAndAccepted() async {
    h.seedEstablishedCall('a', fromReplaces: 'dialog;from-tag=a;to-tag=b');
    h.signaling.emit(AcceptedEvent(line: 0, callId: 'a'));
    await pumpEventQueue();
  }

  Future<void> released() async {
    lockTimers.firstWhere((t) => t.duration == const Duration(seconds: 8)).fire();
    await pumpEventQueue();
  }

  bool settling() => h.bloc.state.activeCalls.single.pullSettling;

  test('a pulled call is settling from its accept until the lock is released', () async {
    start();
    h.seedEstablishedCall('a', fromReplaces: 'dialog;from-tag=a;to-tag=b');
    h.signaling.emit(AcceptedEvent(line: 0, callId: 'a'));
    await pumpEventQueue();

    expect(settling(), isTrue);

    lockTimers.firstWhere((t) => t.duration == const Duration(seconds: 8)).fire();
    await pumpEventQueue();

    expect(settling(), isFalse);
  });

  test('a hold of a pulled call waits until the pull has settled', () async {
    start();
    h.seedEstablishedCall('a', fromReplaces: 'dialog;from-tag=a;to-tag=b');
    h.signaling.emit(AcceptedEvent(line: 0, callId: 'a'));
    await pumpEventQueue();

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    expect(holds(), isEmpty, reason: 'a server re-INVITE may still come');

    lockTimers.firstWhere((t) => t.duration == const Duration(seconds: 8)).fire();
    await pumpEventQueue();

    expect(holds(), hasLength(1));
  });

  test('a hold waits for the answer to an offer of ours that the gateway only acknowledged', () async {
    start();
    h.seedEstablishedCall('a');
    // The far end asks for an offer: the client makes one and sends it.
    h.signaling.emit(const UpdatingCallEvent(line: 0, callId: 'a', caller: '100', callee: '200'));
    await pumpEventQueue();
    final offer = h.signaling.requests.whereType<UpdateRequest>().single;
    expect(offer.jsep['type'], 'offer');
    // The gateway's interim acknowledgement: its re-INVITE is open until the
    // answer comes with the accepted event, and the event queue is free.
    h.signaling.emit(UpdatingEvent(transaction: offer.transaction, line: offer.line, callId: offer.callId));
    await pumpEventQueue();
    expect(h.bloc.state.activeCalls.single.updating, isTrue);

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    expect(holds(), isEmpty, reason: 'it would cross the re-INVITE');

    h.signaling.emit(
      AcceptedEvent(
        line: 0,
        callId: 'a',
        jsep: const {'type': 'answer', 'sdp': 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n'},
      ),
    );
    await pumpEventQueue();

    expect(h.bloc.state.activeCalls.single.updating, isFalse);
    expect(holds(), hasLength(1));
  });

  test('a later accept of a pulled call, an ICE restart answered say, does not lock it again', () async {
    start();
    await pulledAndAccepted();
    await released();
    expect(settling(), isFalse);

    h.signaling.emit(AcceptedEvent(line: 0, callId: 'a'));
    await pumpEventQueue();

    expect(settling(), isFalse);
    expect(lockTimers.where((t) => t.isActive), isEmpty);
  });

  test('a hold and an unhold that both waited send nothing: the last one wins', () async {
    start();
    await pulledAndAccepted();

    await h.bloc.performSetHeld('a', true);
    await h.bloc.performSetHeld('a', false);
    await pumpEventQueue();
    await released();

    expect(holdsAndUnholds(), isEmpty, reason: 'the call is not held, as the last one asked');
  });

  test('a hold, an unhold and a hold that waited send one hold', () async {
    start();
    await pulledAndAccepted();

    await h.bloc.performSetHeld('a', true);
    await h.bloc.performSetHeld('a', false);
    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    await released();

    expect(holdsAndUnholds().map((r) => r.runtimeType), [HoldRequest]);
  });

  test('a hold goes anyway once the wait has run out', () async {
    start(holdNegotiationWait: const Duration(milliseconds: 20));
    await pulledAndAccepted();

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    expect(holds(), isEmpty);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    await pumpEventQueue();

    expect(holds(), hasLength(1));
  });

  test('a hold that waited for a call that ended meanwhile sends nothing', () async {
    start();
    await pulledAndAccepted();

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    h.signaling.emit(const HangupEvent(line: 0, callId: 'a', code: 200, reason: 'test'));
    await pumpEventQueue();

    expect(h.bloc.state.activeCalls, isEmpty);
    expect(holds(), isEmpty);
  });

  test('a hold waiting when the bloc closes is dropped quietly', () async {
    start();
    await pulledAndAccepted();

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();
    await h.close();
    await pumpEventQueue();

    expect(holds(), isEmpty);
  });

  test('a hold of a quiet call goes at once', () async {
    start();
    h.seedEstablishedCall('a');

    await h.bloc.performSetHeld('a', true);
    await pumpEventQueue();

    expect(holds(), hasLength(1));
  });
}

class _LockTimer implements Timer {
  _LockTimer(this.duration, this._callback);

  final Duration duration;
  final void Function() _callback;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;

  void fire() {
    if (!_active) return;
    _active = false;
    _callback();
  }
}
