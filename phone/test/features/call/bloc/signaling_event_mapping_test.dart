import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'call_bloc_harness.dart';

/// Every event the signaling module hands the bloc becomes one bloc event, or
/// none. The events of the bloc are private, so what an event became is read
/// from the bloc's observer: the name of its class and its fields, in the
/// order the class lists them.
class _Recorder extends BlocObserver {
  final events = <Object?>[];

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    events.add(event);
    super.onEvent(bloc, event);
  }
}

class _Case {
  const _Case(this.event, this.becomes, [this.fields = const [], this.callOnLine = false]);

  final Event event;

  /// The class of the bloc event, null when the event has none.
  final String? becomes;
  final List<Object?> fields;

  /// Whether the bloc holds a call on line 0 when the event arrives.
  final bool callOnLine;
}

Matcher _jsep(String type, String sdp) {
  return isA<JsepValue>().having((j) => j.type, 'type', type).having((j) => j.sdp, 'sdp', sdp);
}

const _offer = {'type': 'offer', 'sdp': 'v=0'};

// Only the rows where the bloc decides something are listed: an event dropped,
// an event that needs the call of its line, and the attempt opened for an
// update. Events copied field by field into the bloc event of the same name
// are left out.
final _cases = <_Case>[
  // A change of media in a call that is up.
  _Case(
    UpdatingCallEvent(
      line: 0,
      callId: 'c1',
      callee: '200',
      caller: '100',
      callerDisplayName: 'Ann',
      referredBy: '300',
      replaceCallId: 'r1',
      isFocus: true,
      identityChanged: true,
      jsep: _offer,
    ),
    '_CallSignalingEventCallUpdating',
    [
      0,
      'c1',
      '200',
      '100',
      'Ann',
      '300',
      'r1',
      true,
      true,
      _jsep('offer', 'v=0'),
      // The attempt RemoteUpdateNegotiation opened for it: the first update
      // of this call.
      isA<CallUpdateAttempt>().having((a) => a.callId, 'callId', 'c1').having((a) => a.ordinal, 'ordinal', 1),
    ],
  ),
  _Case(UpdateDeclinedEvent(line: 0, callId: 'c1', code: 488), null),

  // What the other party's app says about itself, in a message this build does not know.
  _Case(UnknownPeerMessageEvent(line: 0, callId: 'c1', type: 'later'), null),

  // Media quality of a line: the event names a line, the bloc event a call.
  _Case(
    IceSlowLinkEvent(line: 0, mid: '0', media: IceMediaType.audio, uplink: true, lost: 7),
    '_CallMutationEventSlowlinkDetected',
    ['c1', true, CallMediaKind.audio, 7],
    true,
  ),
  _Case(IceSlowLinkEvent(line: 0, mid: '0', media: IceMediaType.audio, uplink: true, lost: 7), null),

  // Said by the server about a request of ours that is on its way.
  _Case(CallingEvent(line: 0, callId: 'c1'), null),
  _Case(HangingupEvent(line: 0, callId: 'c1'), null),
  _Case(IceHangupEvent(line: 0, reason: 'DTLS alert'), null),

  // An event the bloc has no branch for.
  _Case(HoldingEvent(line: 0, callId: 'c1'), null),
];

void main() {
  late BlocObserver observerBefore;
  late _Recorder recorder;

  setUp(() {
    observerBefore = Bloc.observer;
    recorder = _Recorder();
    Bloc.observer = recorder;
  });

  tearDown(() => Bloc.observer = observerBefore);

  for (final (index, c) in _cases.indexed) {
    final outcome = c.becomes ?? 'no bloc event';
    final suffix = c.callOnLine ? ' with a call on the line' : '';
    test('#$index ${c.event.runtimeType}$suffix becomes $outcome', () async {
      // The test is about what the event becomes, not about what its handler
      // then does with a bloc that holds no such call: whatever the handler
      // throws stays in this zone. The checks are made outside it.
      final seen = <Object?>[];
      await runZonedGuarded(() async {
        final h = CallBlocHarness();
        if (c.callOnLine) h.seedEstablishedCall('c1', line: 0);
        await pumpEventQueue();
        recorder.events.clear();

        h.signaling.emit(c.event);
        await pumpEventQueue();
        seen.addAll(recorder.events);
        await h.close();
      }, (_, _) {});

      if (c.becomes == null) {
        expect(seen, isEmpty);
        return;
      }
      expect(seen, isNotEmpty);
      final became = seen.first;
      expect(became.runtimeType.toString(), c.becomes);
      expect((became as Equatable).props, c.fields);
    });
  }
}
