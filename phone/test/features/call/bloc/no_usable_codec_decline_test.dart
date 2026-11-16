import 'package:flutter_test/flutter_test.dart';

import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'package:webtrit_phone/models/models.dart';

import 'call_bloc_harness.dart';

/// An incoming call whose offer has no voice codec the person enabled is
/// refused with 488 before the phone rings; one with such a codec rings.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, String> offer(String payloads, List<String> rtpmaps) => {
    'type': 'offer',
    'sdp':
        'v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=audio 9 RTP/AVP $payloads\r\n'
        '${rtpmaps.map((l) => '$l\r\n').join()}',
  };

  CallBlocHarness harness() {
    final h = CallBlocHarness(
      sdpSanitizer: RemoteSdpSanitizer(
        settings: () => EncodingSettings(
          audioProfiles: const [
            (option: RTPCodecProfile.opus, enabled: true),
            (option: RTPCodecProfile.g722, enabled: false),
            (option: RTPCodecProfile.pcmu, enabled: true),
          ],
        ),
      ),
    );
    addTearDown(h.close);
    return h;
  }

  test('an offer of a disabled codec alone is declined with 488 and never rings', () async {
    final h = harness();

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'g722',
        caller: '100',
        callee: '200',
        jsep: offer('9 101', ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']),
      ),
    );
    await pumpEventQueue();

    final decline = h.signaling.requests.whereType<DeclineRequest>().single;
    expect(decline.callId, 'g722');
    expect(decline.code, 488);
    expect(h.bloc.state.activeCalls, isEmpty);
  });

  test('the server\'s hangup that confirms the 488 is not reported as a failed call', () async {
    // The server ends the refused call with the code it was refused with;
    // reported, it would show the person "Unable to complete the call" for
    // a call that never rang.
    final h = harness();

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'g722',
        caller: '100',
        callee: '200',
        jsep: offer('9 101', ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']),
      ),
    );
    await pumpEventQueue();
    expect(h.signaling.requests.whereType<DeclineRequest>().single.code, 488);

    h.signaling.emit(const HangupEvent(line: 0, callId: 'g722', code: 488, reason: 'Not Acceptable Here'));
    await pumpEventQueue();

    expect(h.errors.errors.whereType<CallHangup>(), isEmpty);
    expect(h.terminationQueue.getAll, isEmpty);
  });

  test('a hangup of another code after the 488 is still reported', () async {
    final h = harness();

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'g722',
        caller: '100',
        callee: '200',
        jsep: offer('9 101', ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']),
      ),
    );
    await pumpEventQueue();

    h.signaling.emit(const HangupEvent(line: 0, callId: 'g722', code: 500, reason: 'Server Internal Error'));
    await pumpEventQueue();

    expect(h.errors.errors.whereType<CallHangup>().single.code, 500);
  });

  test('an offer of a disabled codec with no DTMF beside it is declined as well', () async {
    final h = harness();

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'bare',
        caller: '100',
        callee: '200',
        jsep: offer('9', ['a=rtpmap:9 G722/8000']),
      ),
    );
    await pumpEventQueue();

    expect(h.signaling.requests.whereType<DeclineRequest>().single.code, 488);
    expect(h.bloc.state.activeCalls, isEmpty);
  });

  test('the 488 is queued with its code while the signaling cannot send', () async {
    final h = harness();
    h.signaling.sendable = false;

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'g722',
        caller: '100',
        callee: '200',
        jsep: offer('9 101', ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']),
      ),
    );
    await pumpEventQueue();

    expect(h.terminationQueue.requests['g722']?.code, 488);
    expect(h.bloc.state.activeCalls, isEmpty);
  });

  test('an offer with an enabled codec rings as before', () async {
    final h = harness();

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'pcmu',
        caller: '100',
        callee: '200',
        jsep: offer('9 0', ['a=rtpmap:9 G722/8000', 'a=rtpmap:0 PCMU/8000']),
      ),
    );
    await pumpEventQueue();

    expect(h.signaling.requests.whereType<DeclineRequest>(), isEmpty);
    expect(h.bloc.state.activeCalls.map((c) => c.callId), ['pcmu']);
  });

  test('a call that came by push is ended as failed right after its 488', () async {
    final h = harness();
    final call = ActiveCall(
      callId: 'g722',
      line: -1,
      direction: CallDirection.incoming,
      handle: const CallkeepHandle.number('100'),
      createdTime: DateTime(2026),
      video: false,
      processingStatus: CallProcessingStatus.incomingFromPush,
    );
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    h.bloc.emit(h.bloc.state.copyWithPushActiveCall(call));

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'g722',
        caller: '100',
        callee: '200',
        jsep: offer('9 101', ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']),
      ),
    );
    await h.settle(() => h.bloc.state.activeCalls.isEmpty);

    expect(h.signaling.requests.whereType<DeclineRequest>().single.code, 488);
    expect(h.callkeep.endReasons, [(callId: 'g722', reason: CallkeepEndCallReason.failed)]);
    // It rang, so it is in the recents as a call that was not answered.
    expect(h.recents.single.acceptedTime, isNull);
    expect(h.recents.single.hungUpTime, isNotNull);
  });

  test('a call answered from its push is let go at once, the answer not left waiting for an offer', () async {
    final h = harness();
    final call = ActiveCall(
      callId: 'g722',
      line: -1,
      direction: CallDirection.incoming,
      handle: const CallkeepHandle.number('100'),
      createdTime: DateTime(2026),
      video: false,
      processingStatus: CallProcessingStatus.incomingFromPush,
    );
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    h.bloc.emit(h.bloc.state.copyWithPushActiveCall(call));
    await h.bloc.performAnswerCall('g722');
    await pumpEventQueue();

    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'g722',
        caller: '100',
        callee: '200',
        jsep: offer('9 101', ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']),
      ),
    );
    await h.settle(() => h.bloc.state.activeCalls.isEmpty);
    await pumpEventQueue();

    expect(h.signaling.requests.whereType<DeclineRequest>().single.code, 488);
    // One row, written by the refusal: the answer did not run out its wait
    // for the offer and report a second end of the call.
    expect(h.recents, hasLength(1));
    expect(h.errors.errors, isEmpty);
    // The queue of mutations is free again: the next call is taken.
    h.signaling.emit(
      IncomingCallEvent(
        line: 0,
        callId: 'pcmu',
        caller: '100',
        callee: '200',
        jsep: offer('0', ['a=rtpmap:0 PCMU/8000']),
      ),
    );
    await h.settle(() => h.bloc.state.activeCalls.any((c) => c.callId == 'pcmu'));
    await h.bloc.performAnswerCall('pcmu');
    await h.settle(() => h.signaling.requests.whereType<AcceptRequest>().isNotEmpty);
  });
}
