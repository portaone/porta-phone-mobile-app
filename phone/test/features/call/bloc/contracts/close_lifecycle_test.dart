import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/call.dart';

import '../call_bloc_harness.dart' show FakePeerConnection;
import 'call_contract_harness.dart';

/// The contract of the end of the bloc's life.
///
/// Closing the bloc is the one moment everything it owns has to go: the
/// microphone, the peer connections, the timers, the subscriptions, the
/// conference connection. What the contract fixes is that each of them goes
/// once and only once, that the close waits for the work that is still
/// running, and that a callback that arrives after the close - a signaling
/// event, a peer connection event - does not break anything.
///
/// The decomposition that follows moves the owners of these resources into
/// components of their own. The close has to keep releasing all of them, in
/// the same order, and exactly once.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CallContractHarness h;
  tearDown(() => h.close());

  /// A call that is up, with its microphone and its peer connection.
  Future<void> callUp({String callId = 'c1'}) async {
    await h.ringIncomingCall(callId);
    await h.answerIncomingCall(callId);
    await h.acceptIncomingCall(callId);
  }

  test('closing the bloc releases the microphone of the calls it holds', () async {
    h = await CallContractHarness.start();
    await callUp();

    expect(h.media.microphoneLive, isTrue);

    await h.close();

    expect(h.media.microphoneLive, isFalse, reason: 'the microphone the call held is released');
  });

  test('closing the bloc disposes the peer connections of the calls it holds', () async {
    h = await CallContractHarness.start();
    await callUp();

    final peer = h.peerFactory.created.last;
    expect(peer.closes, 0);

    await h.close();

    expect(peer.closes, 1, reason: 'the connection of the call is disposed');
  });

  test('closing the bloc twice releases the resources once', () async {
    h = await CallContractHarness.start();
    await callUp();

    final peer = h.peerFactory.created.last;

    await h.close();
    await h.close();

    expect(peer.closes, 1, reason: 'a second close does not dispose the connection again');
  });

  test('the close waits for the work that is still running', () async {
    h = await CallContractHarness.start();
    await callUp();

    // The server does not answer the hold, so the mutation that carries it is
    // still running when the close begins.
    final gate = HeldWork();
    h.signaling.gate = gate.gate;

    h.bloc.performSetHeld('c1', true);
    await h.settle(() => h.signaling.requests.whereType<HoldRequest>().isNotEmpty);

    var closed = false;
    final closing = h.close().then((_) {
      closed = true;
    });

    await h.pump();
    expect(closed, isFalse, reason: 'the close waits for the handler that is mid-flight');

    gate.release();
    h.signaling.gate = null;
    await closing;

    expect(closed, isTrue);
  });

  test('a signaling event that arrives after the close does not break anything', () async {
    h = await CallContractHarness.start();
    await callUp();

    await h.close();

    // The server says something the bloc no longer listens for. Nothing may
    // throw: the bloc is gone, and the event has nowhere to go.
    h.signaling.emit(IncomingCallEvent(line: 0, callId: 'late', caller: '100', callee: '200'));
    await h.pump();

    expect(h.call('late'), isNull, reason: 'the call that arrived after the close was not taken on');
  });

  /// What a connection still reports once it is closed: `close()` does not stop
  /// its events, so the states of its own closing and a candidate gathered a
  /// moment earlier arrive after it.
  void reportLate(FakePeerConnection peer) {
    peer.onSignalingState?.call(RTCSignalingState.RTCSignalingStateClosed);
    peer.onConnectionState?.call(RTCPeerConnectionState.RTCPeerConnectionStateClosed);
    peer.onIceConnectionState?.call(RTCIceConnectionState.RTCIceConnectionStateClosed);
    peer.onIceCandidate?.call(RTCIceCandidate('candidate:1 1 udp 2122260223 192.0.2.10 54321 typ host', '0', 0));
  }

  test('a peer connection event that arrives after the close does not break anything', () async {
    h = await CallContractHarness.start();
    await callUp();

    final peer = h.peerFactory.created.last;
    await h.close();

    // The bloc is gone, and the event has nowhere to go. Nothing may throw.
    reportLate(peer);
    await h.pump();

    expect(h.call('c1'), isNotNull, reason: 'the state of a closed bloc is left as it was');
  });

  test('a peer connection event that arrives while the close waits does not break anything', () async {
    h = await CallContractHarness.start();
    await callUp();

    final peer = h.peerFactory.created.last;

    // The server does not answer the hold, so the mutation that carries it is
    // still running when the close begins: the bloc has closed its events and
    // its connections, and waits for the handler.
    final gate = HeldWork();
    h.signaling.gate = gate.gate;

    h.bloc.performSetHeld('c1', true);
    await h.settle(() => h.signaling.requests.whereType<HoldRequest>().isNotEmpty);

    final closing = h.close();
    await h.pump();
    var closed = false;
    unawaited(closing.then((_) => closed = true));
    expect(peer.closes, 1, reason: 'the connection of the call is closed');
    expect(closed, isFalse, reason: 'the close waits for the handler that is mid-flight');

    reportLate(peer);
    await h.pump();

    gate.release();
    h.signaling.gate = null;
    await closing;
  });

  test('what a handler adds while the close waits for it does not break anything', () async {
    h = await CallContractHarness.start();
    await callUp();

    // The person hangs up, and the platform has not answered the request when
    // the close begins. It then answers that it does not know the call, and
    // the handler adds the end the platform will not report - to a bloc that
    // takes no more events.
    final answered = Completer<void>();
    h.callkeep.endCallGate = answered;
    h.callkeep.endCallAnswer = CallkeepCallRequestError.unknownCallUuid;

    h.bloc.add(const CallControlEvent.ended('c1'));
    await h.settle(() => h.callkeep.endCalls.contains('c1'));

    var closed = false;
    final closing = h.close().then((_) => closed = true);
    await h.pump();
    expect(closed, isFalse, reason: 'the close waits for the handler that is mid-flight');

    answered.complete();
    await closing;

    expect(closed, isTrue);
  });

  test('a late mute report from the platform does not break anything', () async {
    h = await CallContractHarness.start();
    await callUp();

    await h.close();

    // The platform publishes a mute state for a call the bloc no longer has.
    // The fake relays it to the delegate the way the platform does; the bloc
    // is gone, so there is no delegate to relay to.
    await h.callkeep.setMuted('c1', muted: true);
    await h.pump();

    expect(h.call('c1'), isNotNull);
  });

  test('closing the bloc releases the connection of the room it held', () async {
    h = await CallContractHarness.start(conference: true);
    await h.roomUp();

    // The room's own connection is the last one the factory made: the two
    // calls have theirs, the mixer has one more.
    final mixer = h.peerFactory.created.last;
    expect(mixer.closes, 0);

    await h.close();

    expect(mixer.closes, 1, reason: 'the connection of the room is released');
  });

  test('the room is torn down after the handlers have stopped', () async {
    h = await CallContractHarness.start(conference: true, lines: 3);
    await h.roomUp();

    // The room's own connection is the last one the factory made: the two
    // calls have theirs, the mixer has one more.
    final mixer = h.peerFactory.created.last;

    // A third call, outside the room: a leg of the room is never held on its
    // own, so the hold that keeps a handler running has to belong to a call
    // the room does not own.
    await h.callUp('c', line: 2);

    // The server does not answer the hold, so the mutation that carries it is
    // still running when the close begins.
    final gate = HeldWork();
    h.signaling.gate = gate.gate;

    h.bloc.performSetHeld('c', true);
    await h.settle(() => h.signaling.requests.whereType<HoldRequest>().isNotEmpty);

    var closed = false;
    final closing = h.close().then((_) {
      closed = true;
    });

    await h.pump();
    expect(closed, isFalse, reason: 'the close waits for the handler that is mid-flight');
    expect(mixer.closes, 0, reason: 'the room is still standing while the handler runs');

    gate.release();
    h.signaling.gate = null;
    await closing;

    expect(mixer.closes, 1, reason: 'the room is torn down once the handlers have stopped');
  });

  test('the resources are released before the close waits for the running handler', () async {
    h = await CallContractHarness.start();
    await callUp();

    // The server does not answer the hold, so the mutation that carries it is
    // still running when the close begins.
    final gate = HeldWork();
    h.signaling.gate = gate.gate;

    h.bloc.performSetHeld('c1', true);
    await h.settle(() => h.signaling.requests.whereType<HoldRequest>().isNotEmpty);

    var closed = false;
    final closing = h.close().then((_) {
      closed = true;
    });

    await h.pump();
    expect(closed, isFalse, reason: 'the close waits for the handler that is mid-flight');
    expect(
      h.media.microphoneLive,
      isFalse,
      reason: 'the resources are released before the close waits, so the microphone is already gone',
    );

    gate.release();
    h.signaling.gate = null;
    await closing;

    expect(closed, isTrue);
  });

  test('the peer connections are disposed before the close waits for the running handler', () async {
    h = await CallContractHarness.start();
    await callUp();

    final peer = h.peerFactory.created.last;

    // The server does not answer the hold, so the mutation that carries it is
    // still running when the close begins.
    final gate = HeldWork();
    h.signaling.gate = gate.gate;

    h.bloc.performSetHeld('c1', true);
    await h.settle(() => h.signaling.requests.whereType<HoldRequest>().isNotEmpty);

    var closed = false;
    final closing = h.close().then((_) {
      closed = true;
    });

    await h.pump();
    expect(closed, isFalse, reason: 'the close waits for the handler that is mid-flight');
    expect(
      peer.closes,
      1,
      reason: 'the connections are disposed before the close waits, so the connection is already gone',
    );

    gate.release();
    h.signaling.gate = null;
    await closing;

    expect(closed, isTrue);
  });

  test('the platform is no longer the delegate of the bloc after the close', () async {
    h = await CallContractHarness.start();
    await callUp();

    await h.close();

    // The platform asks the bloc to do something it no longer does. The ask
    // throws, because the bloc that is gone cannot take on work - the
    // platform is not left waiting for an answer that will never come.
    Object? thrown;
    try {
      await h.bloc.performAnswerCall('c1');
    } catch (error) {
      thrown = error;
    }

    expect(thrown, isA<StateError>(), reason: 'a bloc that is closed does not take on work');
    expect((thrown! as StateError).message, contains('Cannot add new events after calling close'));
  });
}
