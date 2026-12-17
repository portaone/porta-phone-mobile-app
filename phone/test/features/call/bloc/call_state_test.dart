import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const _kHandle = CallkeepHandle.number('+380991234567');

ActiveCall _makeCall({
  String callId = 'call-1',
  CallDirection direction = CallDirection.incoming,
  int? line = 0,
  bool video = false,
  CallProcessingStatus processingStatus = CallProcessingStatus.connected,
  bool held = false,
  bool muted = false,
  DateTime? acceptedTime,
  DateTime? hungUpTime,
  Transfer? transfer,
  CallkeepHandle handle = _kHandle,
  String? displayName,
}) {
  return ActiveCall(
    callId: callId,
    direction: direction,
    line: line,
    handle: handle,
    createdTime: DateTime(2024),
    video: video,
    processingStatus: processingStatus,
    held: held,
    muted: muted,
    acceptedTime: acceptedTime,
    hungUpTime: hungUpTime,
    transfer: transfer,
    displayName: displayName,
  );
}

void main() {
  group('CallState screen share of a room', () {
    final a = _makeCall(callId: 'a', acceptedTime: DateTime(2024));
    final b = _makeCall(callId: 'b', line: 1, acceptedTime: DateTime(2024));
    const room = ConferenceState(phase: ConferencePhase.active, legs: {'a': 0, 'b': 1});

    CallState stateOf(ConferenceState conference, {bool conferenceVideo = true, InvitedConferenceVideo? invited}) =>
        CallState(
          activeCalls: [a, b],
          conference: conference,
          conferenceVideo: conferenceVideo,
          screenShareSupported: true,
          invitedVideo: invited,
        );

    test('a leg shares for the room, while the room is up and has video', () {
      expect(stateOf(room).canShareScreen('a'), isTrue);
      expect(stateOf(room.copyWith(phase: ConferencePhase.assembling)).canShareScreen('a'), isFalse);
      expect(stateOf(room.copyWith(videoDisabled: true)).canShareScreen('a'), isFalse);
      expect(stateOf(room, conferenceVideo: false).canShareScreen('a'), isFalse);
    });

    test('a leg shows the room\'s share, an ordinary call its own', () {
      final sharing = stateOf(room).copyWith(
        screenShare: const ScreenShareState(target: RoomScreenShareTarget(), status: ScreenShareStatus.sharing),
      );
      expect(sharing.screenShareOf('a'), ScreenShareStatus.sharing);
      expect(sharing.screenShareOf('b'), ScreenShareStatus.sharing, reason: 'the room\'s, whichever leg');
      expect(sharing.roomScreenShare, ScreenShareStatus.sharing);
      expect(sharing.canShareScreen('a'), isFalse, reason: 'one share at a time');
      final ownCall = stateOf(const ConferenceState()).copyWith(
        screenShare: const ScreenShareState(target: CallScreenShareTarget('a'), status: ScreenShareStatus.starting),
      );
      expect(ownCall.screenShareOf('a'), ScreenShareStatus.starting);
      expect(ownCall.screenShareOf('b'), isNull);
      expect(ownCall.roomScreenShare, isNull);
    });

    test('a call whose far end invited it to a room is told apart by its line', () {
      final state = stateOf(const ConferenceState(), invited: const InvitedConferenceVideo(line: 1));
      expect(state.isInvitationCall('b'), isTrue);
      expect(state.isInvitationCall('a'), isFalse);
    });

    test('the main screen is the presenter\'s, else any received', () {
      final first = ParticipantCamera(stream: FakeStream('s3'), trackId: 't3');
      final second = ParticipantCamera(stream: FakeStream('s4'), trackId: 't4');
      expect(room.copyWith(screens: {3: first, 4: second}, presenter: 4).mainScreen, second);
      expect(room.copyWith(screens: {3: first}, presenter: 1).mainScreen, first, reason: 'the host presents himself');
      expect(room.mainScreen, isNull);
    });
  });

  test('CallState.joinsRoom is only the call placed by the link to join the room', () {
    const state = CallState(
      linkedCall: LinkedCall(callId: 'new', anchorCallId: 'leg', purpose: LinkedCallPurpose.join),
    );
    expect(state.joinsRoom('new'), isTrue);
    expect(state.joinsRoom('leg'), isFalse, reason: 'the anchor is not the call placed');
    for (final purpose in LinkedCallPurpose.values.where((p) => p != LinkedCallPurpose.join)) {
      final other = CallState(
        linkedCall: LinkedCall(callId: 'new', anchorCallId: 'leg', purpose: purpose),
      );
      expect(other.joinsRoom('new'), isFalse, reason: purpose.name);
    }
    expect(const CallState().joinsRoom('new'), isFalse, reason: 'no link');
  });

  group('ActiveCall.remoteVideo', () {
    test('falls back to the video flag when remoteStream is null', () {
      final voiceCall = _makeCall(video: false);
      expect(voiceCall.remoteVideo, isFalse);

      final videoCall = _makeCall(video: true);
      expect(videoCall.remoteVideo, isTrue);
    });

    test('explicit remote camera-off report overrides the video flag', () {
      // Soft mute keeps the negotiated track alive (black frames), so a
      // media_state camera-off report must win over any other video signal.
      final call = _makeCall(video: true).copyWith(remoteCameraEnabled: false);
      expect(call.remoteVideo, isFalse);
    });

    test('remote camera-on report keeps the regular fallbacks', () {
      final videoCall = _makeCall(video: true).copyWith(remoteCameraEnabled: true);
      expect(videoCall.remoteVideo, isTrue);

      // Camera reported on, but neither a track nor the video flag yet -
      // nothing to present.
      final voiceCall = _makeCall(video: false).copyWith(remoteCameraEnabled: true);
      expect(voiceCall.remoteVideo, isFalse);
    });
  });

  test('ActiveCallIterableExtension.current is the last call not held, else the last; nonCurrent the rest', () {
    final held1 = _makeCall(callId: 'h1', held: true);
    final held2 = _makeCall(callId: 'h2', held: true);
    final active1 = _makeCall(callId: 'a1');
    final active2 = _makeCall(callId: 'a2');
    for (final (calls, current) in [
      ([active1], active1),
      ([held1, active1], active1),
      ([held1, held2], held2),
      ([active1, active2], active2),
    ]) {
      expect(calls.current, same(current), reason: calls.map((c) => c.callId).join(','));
    }
    expect([active1].nonCurrent, isEmpty);
    expect([held1, active1].nonCurrent, equals([held1]));
  });

  test('the blind transfer picking call is the one with BlindTransferInitiated', () {
    final regular = _makeCall(callId: 'c1');
    final withTransfer = _makeCall(callId: 'c2', transfer: const Transfer.blindTransferInitiated());
    expect([regular, _makeCall(callId: 'c3')].blindTransferPickingCall, isNull);
    expect(CallState(activeCalls: [regular]).isBlindTransferInitiated, isFalse);
    expect([regular, withTransfer].blindTransferPickingCall, same(withTransfer));
    expect(CallState(activeCalls: [regular, withTransfer]).isBlindTransferInitiated, isTrue);
  });

  test('ActiveCallIterableExtension.worstNetworkQuality: an active warning beats a recovered one', () {
    const mild = CallNetworkQuality(
      severity: CallNetworkQualitySeverity.mild,
      uplink: true,
      media: CallMediaKind.audio,
    );
    const severe = CallNetworkQuality(
      severity: CallNetworkQualitySeverity.severe,
      uplink: false,
      media: CallMediaKind.audio,
    );
    const recovered = CallNetworkQuality(
      severity: CallNetworkQualitySeverity.severe,
      uplink: true,
      media: CallMediaKind.audio,
      recovered: true,
    );
    for (final (name, first, second, worst) in [
      ('every stream healthy', null, null, null),
      ('the higher severity across calls', mild, severe, severe),
      ('an active warning beats a recovered confirmation', recovered, mild, mild),
      ('a recovered confirmation when it is the only signal', recovered, null, recovered),
    ]) {
      final calls = [
        _makeCall(callId: 'c1').copyWith(networkQuality: first),
        _makeCall(callId: 'c2').copyWith(networkQuality: second),
      ];
      expect(calls.worstNetworkQuality, worst, reason: name);
    }
  });

  test('CallState.focusedCall is the selected call, else current', () {
    final held = _makeCall(callId: 'held', held: true);
    final active = _makeCall(callId: 'active', held: false);
    for (final (name, state, focused) in [
      ('no calls', const CallState(), null),
      ('no selection: current', CallState(activeCalls: [held, active]), 'active'),
      ('the selection wins over current', CallState(activeCalls: [held, active], selectedCallId: 'held'), 'held'),
      ('a selection of a call gone: current', CallState(activeCalls: [active], selectedCallId: 'gone'), 'active'),
    ]) {
      expect(state.focusedCall?.callId, focused, reason: name);
    }
  });

  test('CallState.copyWithSelectedCall selects a known call and leaves the state alone for an unknown one', () {
    final state = CallState(
      activeCalls: [
        _makeCall(callId: 'c1'),
        _makeCall(callId: 'c2'),
      ],
    );
    expect(state.copyWithSelectedCall('c2').selectedCallId, 'c2');
    final next = state.copyWithSelectedCall('ghost');
    expect(next.selectedCallId, isNull);
    expect(next, same(state));
  });

  group('CallState.copyWithPopActiveCall — selection clamp', () {
    test('clears selectedCallId when the selected call is removed and none is ringing', () {
      final c1 = _makeCall(callId: 'c1');
      final c2 = _makeCall(callId: 'c2', acceptedTime: DateTime(2024));
      final state = CallState(activeCalls: [c1, c2], selectedCallId: 'c1');
      final next = state.copyWithPopActiveCall('c1');
      expect(next.selectedCallId, isNull);
      // focusedCall falls back to the surviving call.
      expect(next.focusedCall?.callId, 'c2');
    });

    test('re-focuses the next ringing incoming call when the selected call is removed', () {
      final selected = _makeCall(callId: 'selected');
      final answered = _makeCall(callId: 'answered', acceptedTime: DateTime(2024));
      final ringing = _makeCall(callId: 'ringing', processingStatus: CallProcessingStatus.incomingFromOffer);
      final state = CallState(activeCalls: [selected, answered, ringing], selectedCallId: 'selected');
      final next = state.copyWithPopActiveCall('selected');
      // The remaining ringing incoming call still demands a decision.
      expect(next.selectedCallId, 'ringing');
      expect(next.focusedCall?.callId, 'ringing');
    });

    test('keeps selectedCallId when a different call is removed', () {
      final c1 = _makeCall(callId: 'c1');
      final c2 = _makeCall(callId: 'c2');
      final state = CallState(activeCalls: [c1, c2], selectedCallId: 'c2');
      final next = state.copyWithPopActiveCall('c1');
      expect(next.selectedCallId, 'c2');
      expect(next.focusedCall?.callId, 'c2');
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — copyWithPushActiveCall auto-focus
  // ---------------------------------------------------------------------------

  group('CallState.copyWithPushActiveCall — auto-focus', () {
    test('a new ringing incoming call grabs the focus', () {
      final answered = _makeCall(callId: 'answered', acceptedTime: DateTime(2024));
      final state = CallState(activeCalls: [answered], selectedCallId: 'answered');
      final incoming = _makeCall(callId: 'incoming', processingStatus: CallProcessingStatus.incomingFromOffer);
      final next = state.copyWithPushActiveCall(incoming);
      expect(next.selectedCallId, 'incoming');
      expect(next.focusedCall?.callId, 'incoming');
    });

    test('an incoming call restored after a reconnect keeps the selection', () {
      // It was answered before; it is not yet marked accepted only because the
      // restore has not got that far.
      final answered = _makeCall(callId: 'answered', acceptedTime: DateTime(2024));
      final state = CallState(activeCalls: [answered], selectedCallId: 'answered');
      final restored = _makeCall(callId: 'restored', processingStatus: CallProcessingStatus.incomingRestoringMedia);
      expect(state.copyWithPushActiveCall(restored).selectedCallId, 'answered');
    });

    test('any other call keeps the selection: the one who placed it focuses it', () {
      final answered = _makeCall(callId: 'answered', acceptedTime: DateTime(2024));
      final state = CallState(activeCalls: [answered], selectedCallId: 'answered');
      final outgoing = _makeCall(callId: 'outgoing', direction: CallDirection.outgoing);
      final next = state.copyWithPushActiveCall(outgoing);
      expect(next.selectedCallId, 'answered');
    });
  });

  group('CallState.copyWithFocusOnPlacedCall', () {
    ActiveCall placed(String callId, {int line = 2}) => _makeCall(
      callId: callId,
      line: line,
      direction: CallDirection.outgoing,
      processingStatus: CallProcessingStatus.outgoingCreated,
    );

    test('focuses the placed call, and gives the selection back when it ends', () {
      // 'a' is chosen and comes first; 'b' is held after it, so `current`
      // alone would land on 'b' once the placed call is gone.
      final a = _makeCall(callId: 'a', line: 0, held: true, acceptedTime: DateTime(2024));
      final b = _makeCall(callId: 'b', line: 1, held: true, acceptedTime: DateTime(2024));
      final state = CallState(activeCalls: [a, b], selectedCallId: 'a');

      final placing = state.copyWithPushActiveCall(placed('c')).copyWithFocusOnPlacedCall('c');
      expect(placing.focusedCall?.callId, 'c');

      final ended = placing.copyWithPopActiveCall('c');
      expect(ended.selectedCallId, 'a');
      expect(ended.placedCallFocus, isNull);
      expect(ended.focusedCall?.callId, 'a');
    });

    test('beside a room it takes the focus from the room, which has it back once the call joins', () {
      final legA = _makeCall(callId: 'leg-a', line: 0, acceptedTime: DateTime(2024));
      final legB = _makeCall(callId: 'leg-b', line: 1, acceptedTime: DateTime(2024));
      const room = ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'leg-a': 0, 'leg-b': 1});
      final state = CallState(activeCalls: [legA, legB], conference: room);
      expect(state.focusedCall?.callId, 'leg-a');

      final outgoing = placed('outgoing');
      final next = state.copyWithPushActiveCall(outgoing).copyWithFocusOnPlacedCall('outgoing');
      expect(next.focusedCall?.callId, 'outgoing');

      final joined = next
          .copyWith(
            activeCalls: [
              legA,
              legB,
              outgoing.copyWith(acceptedTime: DateTime(2024)),
            ],
            conference: room.copyWith(legs: {...room.legs, 'outgoing': 2}),
          )
          .copyWithPlacedCallFocusSettled();
      expect(joined.focusedCall?.callId, 'leg-a');
      // Given back, so a room that comes apart later does not hand the focus
      // to a call nobody picked.
      expect(joined.selectedCallId, isNull);
      expect(joined.placedCallFocus, isNull);
    });

    test('joined into a room, the call gives the selection back to the call it was placed from', () {
      final b = _makeCall(callId: 'b', line: 0, held: true, acceptedTime: DateTime(2024));
      final c = placed('c', line: 1);
      final state = CallState(
        activeCalls: [b],
        selectedCallId: 'b',
      ).copyWithPushActiveCall(c).copyWithFocusOnPlacedCall('c');

      final joined = state
          .copyWith(
            activeCalls: [
              b.copyWith(held: false),
              c.copyWith(acceptedTime: DateTime(2024)),
            ],
            conference: const ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'b': 0, 'c': 1}),
          )
          .copyWithPlacedCallFocusSettled();
      expect(joined.selectedCallId, 'b');

      final dissolved = joined.copyWith(conference: const ConferenceState());
      expect(dissolved.focusedCall?.callId, 'b');
    });

    test('a ringing incoming call keeps the focus', () {
      final answered = _makeCall(callId: 'answered', line: 0, held: true, acceptedTime: DateTime(2024));
      final ringing = _makeCall(callId: 'ringing', line: 1, processingStatus: CallProcessingStatus.incomingFromOffer);
      final state = CallState(activeCalls: [answered], selectedCallId: 'answered').copyWithPushActiveCall(ringing);

      final next = state.copyWithPushActiveCall(placed('outgoing')).copyWithFocusOnPlacedCall('outgoing');
      expect(next.focusedCall?.callId, 'ringing');
    });

    test('a selection the person makes meanwhile is not overridden when the call ends', () {
      final a = _makeCall(callId: 'a', line: 0, held: true, acceptedTime: DateTime(2024));
      final b = _makeCall(callId: 'b', line: 1, held: true, acceptedTime: DateTime(2024));
      final state = CallState(
        activeCalls: [a, b],
        selectedCallId: 'a',
      ).copyWithPushActiveCall(placed('c')).copyWithFocusOnPlacedCall('c').copyWithSelectedCall('b');

      expect(state.placedCallFocus, isNull);
      expect(state.copyWithPopActiveCall('a').copyWithPopActiveCall('c').selectedCallId, 'b');
    });

    test('the call to give back to ending first leaves nothing to give back to', () {
      final a = _makeCall(callId: 'a', line: 0, held: true, acceptedTime: DateTime(2024));
      final state = CallState(
        activeCalls: [a],
        selectedCallId: 'a',
      ).copyWithPushActiveCall(placed('c')).copyWithFocusOnPlacedCall('c').copyWithPopActiveCall('a');

      expect(state.placedCallFocus, (callId: 'c', returnsTo: null));
      expect(state.selectedCallId, 'c');
    });
  });

  test('CallState.otherCallIds returns every other call id in list order', () {
    final held = _makeCall(callId: 'held', held: true, acceptedTime: DateTime(2024));
    final active = _makeCall(callId: 'active', acceptedTime: DateTime(2024));
    final incoming = _makeCall(callId: 'incoming', processingStatus: CallProcessingStatus.incomingFromOffer);
    final state = CallState(activeCalls: [held, active, incoming]);

    expect(state.otherCallIds('incoming'), ['held', 'active']);
  });

  group('CallState with a conference room', () {
    // Scenario: two calls merged into a room, a third call held outside it.
    // The legs are what the user is in: no plan holds or resumes them.
    final legA = _makeCall(callId: 'leg-a', line: 0, acceptedTime: DateTime(2024));
    final legB = _makeCall(callId: 'leg-b', line: 1, acceptedTime: DateTime(2024));
    final outside = _makeCall(callId: 'outside', line: 2, held: true, acceptedTime: DateTime(2024));
    const room = ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'leg-a': 0, 'leg-b': 1});
    final state = CallState(activeCalls: [legA, legB, outside], conference: room);

    test('membershipFrom counts the server list against what the client holds', () {
      // The list names a leg this client has, a call it has but never recorded
      // as a leg, and a participant it has no call for at all - and stops
      // naming leg-b.
      final plan = state.membershipFrom(const [
        ConferenceParticipant(line: 0, callId: 'leg-a', muted: true),
        ConferenceParticipant(line: 2, callId: 'outside'),
        ConferenceParticipant(line: 3, callId: 'unknown'),
      ]);

      expect(plan.legs, {'leg-a': 0, 'outside': 2}, reason: 'a participant with no call behind it is not a leg');
      expect(plan.adopted, ['outside'], reason: 'the server counts it in the mix, so its connection must go quiet');
      expect(plan.vanished, ['leg-b'], reason: 'a leg the list no longer names is a call again');
      expect(plan.unheld, ['outside'], reason: 'the server un-holds a leg as it joins, with no event for it');
      expect(plan.muteChanges, {'leg-a': true}, reason: 'only what changed is worth telling a leg');
    });

    test('roomAudio holds the two reasons a room goes quiet, and keeps them apart', () {
      // A mute is the host's own and closes one direction; standing aside for a
      // call outside the room closes both. They meet in one intent and stay
      // independent causes - which is what lets a mute outlive the call.
      final muted = room.copyWith(selfMuted: true);
      expect(state.roomAudio, const CallAudio(microphone: true, audible: true));
      expect(state.copyWith(conference: muted).roomAudio, const CallAudio(microphone: false, audible: true));

      final aside = state.copyWith(activeCalls: [legA, legB, outside.copyWith(held: false)]);
      expect(aside.roomAudio, const CallAudio.silent(), reason: 'standing aside closes both directions');
      expect(aside.copyWith(conference: muted).roomAudio, const CallAudio.silent());
      expect(
        state.copyWith(conference: muted).roomAudio,
        const CallAudio(microphone: false, audible: true),
        reason: 'the mute set before that call outlives it, with nothing to restore',
      );
    });

    test('audioFor says what each connection carries, and a leg carries nothing', () {
      // One rule for who is heard, read off the state: a leg speaks and listens
      // through the room's own connection, so its own one carries nothing - or
      // the host would be heard twice and hear himself.
      expect(state.audioFor('leg-a'), const CallAudio.silent());
      expect(state.audioFor('outside'), const CallAudio(microphone: true, audible: true));
      expect(
        state.copyWithMappedActiveCall('outside', (call) => call.copyWith(muted: true)).audioFor('outside'),
        const CallAudio(microphone: false, audible: true),
        reason: 'a muted call still hears the far end',
      );
      expect(
        state
            .copyWithMappedActiveCall('outside', (call) => call.copyWith(transition: CallTransition.releasedFromRoom))
            .audioFor('outside'),
        const CallAudio.silent(),
        reason: 'a leg the room handed back stays silent until its resume lands',
      );
      expect(state.audioFor('gone'), const CallAudio.silent(), reason: 'no call to carry it');
    });

    test('otherCallIds leaves the legs out', () {
      final incoming = _makeCall(callId: 'incoming', line: 3, processingStatus: CallProcessingStatus.incomingFromOffer);
      final withIncoming = state.copyWith(activeCalls: [legA, legB, outside, incoming]);

      expect(withIncoming.otherCallIds('incoming'), ['outside']);
    });

    test('otherCallIdsToHold leaves the legs out', () {
      final resumed = state.copyWith(activeCalls: [legA, legB, outside.copyWith(held: false)]);

      expect(resumed.otherCallIdsToHold('outside'), isEmpty, reason: 'the legs are live but not to be held');
    });

    test('callIdsToHoldBeforeOutgoing leaves the legs out', () {
      final live = state.copyWith(activeCalls: [legA, legB, outside.copyWith(held: false)]);

      expect(live.callIdsToHoldBeforeOutgoing, ['outside']);
      expect(CallState(activeCalls: [legA, legB]).callIdsToHoldBeforeOutgoing, ['leg-a', 'leg-b'], reason: 'no room');
    });

    test('focusedCall is the first leg by line while the room is the only conversation', () {
      // The first leg by line is deliberately NOT what `current` would pick:
      // that is the last call not held, which here would be the outside one.
      final legs = state.copyWith(activeCalls: [legB, legA, outside]);

      expect(legs.focusedCall?.callId, 'leg-a');
      expect(
        legs.copyWith(selectedCallId: 'outside').focusedCall?.callId,
        'leg-a',
        reason: 'a held call chosen before the room existed is not the conversation in use',
      );
      expect(
        CallState(activeCalls: [legB, legA, outside.copyWith(held: false)]).focusedCall?.callId,
        'outside',
        reason: 'no room: current = last not held',
      );
    });

    test('a live call outside the room takes the focus from it', () {
      // The room stands aside for it (conferenceMustPark), so the grid must
      // act on the conversation the host is in: its microphone, its hold, its
      // hangup. Acting on the room there would offer a mute nobody can hear
      // and a hangup that ends the room mid-sentence with somebody else.
      final live = state.copyWith(activeCalls: [legB, legA, outside.copyWith(held: false)]);

      expect(live.focusedCall?.callId, 'outside');
      // And a selection does not move it off the audio: the hold that would put
      // the room back can be refused, leaving the grid on a room nobody hears.
      expect(
        live.copyWith(selectedCallId: 'leg-b').focusedCall?.callId,
        'outside',
        reason: 'with a room up the focus follows what is audible, not what was tapped',
      );
      final ringing = _makeCall(callId: 'ringing', line: 4, processingStatus: CallProcessingStatus.incomingFromOffer);
      expect(
        live.copyWith(activeCalls: [...live.activeCalls, ringing], selectedCallId: 'ringing').focusedCall?.callId,
        'ringing',
        reason: 'a ringing call demands a decision and is in neither conversation',
      );
    });

    test('mergeableCallIds takes answered audio calls outside the room and not in transfer', () {
      final video = _makeCall(callId: 'video', line: 3, video: true, acceptedTime: DateTime(2024));
      final ringing = _makeCall(callId: 'ringing', line: 4, processingStatus: CallProcessingStatus.incomingFromOffer);
      final transferring = _makeCall(
        callId: 'transferring',
        line: 5,
        acceptedTime: DateTime(2024),
        transfer: const Transfer.blindTransferInitiated(),
      );
      final another = _makeCall(callId: 'another', line: 6, acceptedTime: DateTime(2024));
      final s = state.copyWith(activeCalls: [legA, legB, outside, video, ringing, transferring, another]);

      expect(s.mergeableCallIds, ['outside', 'another']);
    });

    test('concerns takes an unnamed room as this one and a named other as somebody else', () {
      expect(state.conference.concerns(7), isTrue);
      expect(state.conference.concerns(null), isTrue, reason: 'a failure before the room was named');
      expect(state.conference.concerns(6), isFalse);
      const assembling = ConferenceState(phase: ConferencePhase.assembling, legs: {'leg-a': 0});
      expect(assembling.concerns(6), isTrue, reason: 'no id here yet, so nothing to tell apart');
    });

    test('mergeableLines names each asked-for call by its line, and skips the rest', () {
      final ringing = _makeCall(callId: 'ringing', line: 4, processingStatus: CallProcessingStatus.incomingFromOffer);
      final another = _makeCall(callId: 'another', line: 6, acceptedTime: DateTime(2024));
      final s = state.copyWith(activeCalls: [legA, legB, outside, ringing, another]);

      expect(s.mergeableLines(['outside', 'another', 'ringing', 'leg-a', 'gone']), {'outside': 2, 'another': 6});
    });

    test('canMerge needs the capability, no room yet, and two mergeable calls', () {
      final two = CallState(activeCalls: [legA, legB]);

      expect(two.canMerge(isConferenceEnabled: true), isTrue);
      expect(two.canMerge(isConferenceEnabled: false), isFalse);
      expect(CallState(activeCalls: [legA]).canMerge(isConferenceEnabled: true), isFalse);
      expect(state.canMerge(isConferenceEnabled: true), isFalse, reason: 'a room is already up');
    });

    test('canAdd needs an established room and a call outside it that can join', () {
      expect(state.canAdd(isConferenceEnabled: true), isTrue, reason: 'the held call outside the room can join');
      expect(state.canAdd(isConferenceEnabled: false), isFalse);

      // The offer has not arrived, so the room is not this client's to add to.
      final assembling = state.copyWith(
        conference: const ConferenceState(phase: ConferencePhase.assembling, legs: {'leg-a': 0, 'leg-b': 1}),
      );
      expect(assembling.canAdd(isConferenceEnabled: true), isFalse);

      // Nothing outside the room: the legs themselves never qualify.
      final closed = CallState(activeCalls: [legA, legB], conference: room);
      expect(closed.canAdd(isConferenceEnabled: true), isFalse);
      expect(CallState(activeCalls: [legA, legB]).canAdd(isConferenceEnabled: true), isFalse, reason: 'no room');
    });
  });

  // The single intents (answeredEndingOthers / answeredHoldingOthers /
  // resumedHoldingOthers) dispatch exactly these ordered primitive events. The
  // state layer only supplies the other-call ids (CallState.otherCallIds); the
  // plans live on the event layer (CallControlEvent).
  test('CallControlEvent combined-action plans act on the others in order, then on the target', () {
    for (final (name, plan, expected) in [
      (
        'answer ending others',
        CallControlEvent.answerEndingOthersPlan('incoming', ['held', 'active']),
        const [
          CallControlEvent.ended('held', endedBy: CallkeepEndedBy.user),
          CallControlEvent.ended('active', endedBy: CallkeepEndedBy.user),
          CallControlEvent.answered('incoming'),
        ],
      ),
      (
        'answer ending no others',
        CallControlEvent.answerEndingOthersPlan('incoming', []),
        const [CallControlEvent.answered('incoming')],
      ),
      (
        'answer holding others',
        CallControlEvent.answerHoldingOthersPlan('incoming', ['active']),
        const [CallControlEvent.setHeld('active', true), CallControlEvent.answered('incoming')],
      ),
      (
        'answer holding no others',
        CallControlEvent.answerHoldingOthersPlan('incoming', []),
        const [CallControlEvent.answered('incoming')],
      ),
      (
        'resume holding others',
        CallControlEvent.resumeHoldingOthersPlan('held', ['active']),
        const [CallControlEvent.setHeld('active', true), CallControlEvent.setHeld('held', false)],
      ),
      (
        'resume holding no others',
        CallControlEvent.resumeHoldingOthersPlan('held', []),
        const [CallControlEvent.setHeld('held', false)],
      ),
    ]) {
      expect(plan, expected, reason: name);
    }
  });

  group('CallState.otherCallIdsToHold', () {
    test('returns only the other answered, not-held calls', () {
      final live = _makeCall(callId: 'live', acceptedTime: DateTime(2024));
      final held = _makeCall(callId: 'held', acceptedTime: DateTime(2024), held: true);
      final ringing = _makeCall(callId: 'ringing', processingStatus: CallProcessingStatus.incomingFromOffer);
      final target = _makeCall(callId: 'target', acceptedTime: DateTime(2024), held: true);
      final state = CallState(activeCalls: [live, held, ringing, target]);

      // Already-held and still-ringing calls do not need holding; the target
      // itself is excluded.
      expect(state.otherCallIdsToHold('target'), ['live']);
    });
  });

  test('CallControlEvent.answerFocused holds the others if it can, else ends them, else just answers', () {
    for (final (holdable, nonRinging, expected) in [
      (true, true, const CallControlEvent.answeredHoldingOthers('incoming')),
      (false, true, const CallControlEvent.answeredEndingOthers('incoming')),
      (false, false, const CallControlEvent.answered('incoming')),
    ]) {
      expect(
        CallControlEvent.answerFocused('incoming', hasHoldableOthers: holdable, hasNonRingingOthers: nonRinging),
        expected,
        reason: 'holdable: $holdable, non-ringing: $nonRinging',
      );
    }
  });

  test('CallState.display follows the calls and the minimized flag', () {
    final call = _makeCall();
    for (final (state, display) in [
      (const CallState(), CallDisplay.none),
      (const CallState(minimized: false), CallDisplay.noneScreen),
      (CallState(activeCalls: [call]), CallDisplay.screen),
      (CallState(activeCalls: [call], minimized: true), CallDisplay.overlay),
    ]) {
      expect(state.display, display, reason: 'calls: ${state.activeCalls.length}, minimized: ${state.minimized}');
    }
  });

  test('CallState.shouldListenToProximity is on for a voice call, minimized or not', () {
    for (final (name, state, listens) in [
      ('voice call', CallState(activeCalls: [_makeCall(video: false)]), true),
      ('no calls', const CallState(), false),
      ('video call', CallState(activeCalls: [_makeCall(video: true)]), false),
      ('voice call minimized (overlay)', CallState(activeCalls: [_makeCall(video: false)], minimized: true), true),
    ]) {
      expect(state.shouldListenToProximity, listens, reason: name);
    }
  });

  test('CallState.takeIdleLine takes a free main line; guest calls take none', () {
    CallState.lastUsedLine = null;
    for (final (name, state, line) in [
      ('no lines', const CallState(linesCount: 0), null),
      ('two lines, none busy', const CallState(linesCount: 2), 0),
      ('line 0 busy', CallState(linesCount: 2, activeCalls: [_makeCall(line: 0)]), 1),
      (
        'every line busy',
        CallState(
          linesCount: 2,
          activeCalls: [
            _makeCall(callId: 'c0', line: 0),
            _makeCall(callId: 'c1', line: 1),
          ],
        ),
        null,
      ),
      ('a guest call on no line', CallState(linesCount: 1, activeCalls: [_makeCall(callId: 'guest', line: null)]), 0),
    ]) {
      expect(state.takeIdleLine(), line, reason: name);
    }
  });

  test('CallState.copyWithPopActiveCall resets minimized with the last call and keeps it otherwise', () {
    final c1 = _makeCall(callId: 'c1');
    final c2 = _makeCall(callId: 'c2');
    expect(CallState(activeCalls: [c1], minimized: false).copyWithPopActiveCall('c1').minimized, isNull);
    final next = CallState(activeCalls: [c1, c2], minimized: false).copyWithPopActiveCall('c1');
    expect(next.activeCalls, [c2]);
    expect(next.minimized, false);
  });

  test('onlyBuiltIn holds for the earpiece and the speaker, not with bluetooth', () {
    final earpiece = CallAudioDevice(type: CallAudioDeviceType.earpiece);
    expect([earpiece, CallAudioDevice(type: CallAudioDeviceType.speaker)].onlyBuiltIn, isTrue);
    expect([earpiece, CallAudioDevice(type: CallAudioDeviceType.bluetooth)].onlyBuiltIn, isFalse);
  });

  test('CallServiceState.status: no network, then a connect error, else in progress', () {
    for (final (state, status) in [
      (const CallServiceState(networkStatus: NetworkStatus.none), CallStatus.connectivityNone),
      (const CallServiceState(lastSignalingClientConnectError: 'timeout'), CallStatus.connectError),
      (const CallServiceState(signalingClientStatus: SignalingClientStatus.connecting), CallStatus.inProgress),
    ]) {
      expect(state.status, status);
    }
  });

  test('JsepValue finds audio and video sections, an audio one on port 0 is none', () {
    const audioSdp = 'm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n';
    const videoSdp = 'm=video 9 UDP/TLS/RTP/SAVPF 96\r\n';
    const disabledAudioSdp = 'm=audio 0 RTP/AVP 0\r\n';
    for (final (sdp, audio, video) in [
      (audioSdp, true, false),
      (disabledAudioSdp, false, false),
      (videoSdp, false, true),
      ('$audioSdp$videoSdp', true, true),
      (null, false, false),
    ]) {
      final jsep = JsepValue({'type': 'offer', 'sdp': sdp});
      expect(jsep.hasAudio, audio, reason: '$sdp');
      expect(jsep.hasVideo, video, reason: '$sdp');
    }
  });

  // ---------------------------------------------------------------------------
  // CallState.toLinesState
  // ---------------------------------------------------------------------------

  const kRegistered = CallServiceState(registration: Registration(status: RegistrationStatus.registered));

  test('CallState.toLinesState is blank before the handshake, whatever the calls', () {
    final state = CallState(linesCount: 0);
    expect(state.isHandshakeEstablished, isFalse);
    expect(state.toLinesState(), LinesState.blank());
    expect(state.toLinesState().isBlank, isTrue);
    expect(CallState(linesCount: 0, activeCalls: [_makeCall(line: null)]).toLinesState(), LinesState.blank());
  });

  test('CallState.toLinesState after the handshake puts each call on its main line or the guest line', () {
    LineState inUse(String callId) => LineState.inUse(callId: callId, ringingOnly: false);
    for (final (name, linesCount, calls, mainLines, guestLine) in [
      ('no main lines, no calls', 0, <ActiveCall>[], <LineState>[], LineState.idle()),
      ('no main lines, a guest call', 0, [_makeCall(line: null)], <LineState>[], inUse('call-1')),
      ('no calls', 2, <ActiveCall>[], [LineState.idle(), LineState.idle()], LineState.idle()),
      ('a call on line 0', 2, [_makeCall(callId: 'c1', line: 0)], [inUse('c1'), LineState.idle()], LineState.idle()),
      ('a call on line 1', 2, [_makeCall(callId: 'c1', line: 1)], [LineState.idle(), inUse('c1')], LineState.idle()),
      (
        'a call on every line',
        2,
        [_makeCall(callId: 'c1', line: 0), _makeCall(callId: 'c2', line: 1)],
        [inUse('c1'), inUse('c2')],
        LineState.idle(),
      ),
      (
        'a guest call beside a main one',
        2,
        [_makeCall(callId: 'c1', line: 0), _makeCall(callId: 'c2', line: null)],
        [inUse('c1'), LineState.idle()],
        inUse('c2'),
      ),
      ('one line taken, no guest call', 1, [_makeCall(callId: 'c1', line: 0)], [inUse('c1')], LineState.idle()),
    ]) {
      final result = CallState(
        linesCount: linesCount,
        callServiceState: kRegistered,
        activeCalls: calls,
      ).toLinesState();
      expect(result.isBlank, isFalse, reason: name);
      expect(result.mainLines, mainLines, reason: name);
      expect(result.guestLine, guestLine, reason: name);
    }
  });

  test('CallState.toLinesState marks an incoming call with no answer started here as ringing only', () {
    final state = CallState(
      linesCount: 2,
      callServiceState: kRegistered,
      activeCalls: [
        _makeCall(callId: 'c1', line: 0, processingStatus: CallProcessingStatus.incomingFromOffer),
        _makeCall(callId: 'c2', line: 1, processingStatus: CallProcessingStatus.incomingSubmittedAnswer),
      ],
    );
    final result = state.toLinesState();
    expect(result.mainLines, [
      LineState.inUse(callId: 'c1', ringingOnly: true),
      LineState.inUse(callId: 'c2', ringingOnly: false),
    ]);
  });

  test('ActiveCall.isRingingOnly: an incoming call nobody started to answer here', () {
    for (final (name, call, ringingOnly) in [
      ('rings from a push', _makeCall(processingStatus: CallProcessingStatus.incomingFromPush), true),
      ('rings from an offer', _makeCall(processingStatus: CallProcessingStatus.incomingFromOffer), true),
      ('ends with no answer started', _makeCall(processingStatus: CallProcessingStatus.disconnecting), true),
      for (final status in [
        CallProcessingStatus.incomingSubmittedAnswer,
        CallProcessingStatus.incomingPerformingStarted,
        CallProcessingStatus.incomingInitializingMedia,
        CallProcessingStatus.incomingRestoringMedia,
        CallProcessingStatus.incomingAnswering,
        CallProcessingStatus.connected,
      ])
        ('answer started: $status', _makeCall(processingStatus: status), false),
      (
        'accepted',
        _makeCall(processingStatus: CallProcessingStatus.disconnecting, acceptedTime: DateTime(2026)),
        false,
      ),
      (
        'outgoing',
        _makeCall(direction: CallDirection.outgoing, processingStatus: CallProcessingStatus.disconnecting),
        false,
      ),
    ]) {
      expect(call.isRingingOnly, ringingOnly, reason: name);
    }
  });

  // ---------------------------------------------------------------------------
  // CallState.callsToTerminate - handshake reconciliation
  // ---------------------------------------------------------------------------

  test('CallState.callsToTerminate ends a call the handshake does not list, unless its offer is not sent yet', () {
    for (final (name, call, listed, terminated) in [
      ('connected, not listed', _makeCall(callId: 'c1'), <String>{}, true),
      ('connected, listed', _makeCall(callId: 'c1'), {'c1'}, false),
      for (final status in [
        CallProcessingStatus.outgoingCreated,
        CallProcessingStatus.outgoingCreatedFromRefer,
        CallProcessingStatus.outgoingConnectingToSignaling,
        CallProcessingStatus.outgoingInitializingMedia,
        CallProcessingStatus.outgoingOfferPreparing,
      ])
        (
          'outgoing before its offer: $status',
          _makeCall(callId: 'c1', direction: CallDirection.outgoing, processingStatus: status),
          <String>{},
          false,
        ),
      for (final status in [CallProcessingStatus.outgoingOfferSent, CallProcessingStatus.outgoingRinging])
        (
          'outgoing after its offer: $status',
          _makeCall(callId: 'c1', direction: CallDirection.outgoing, processingStatus: status),
          <String>{},
          true,
        ),
    ]) {
      expect(CallState(activeCalls: [call]).callsToTerminate(listed), terminated ? [call] : isEmpty, reason: name);
    }
  });

  test('CallState.callsToTerminate keeps a call before its offer while ending the others', () {
    final inFlight = _makeCall(
      callId: 'in-flight',
      direction: CallDirection.outgoing,
      processingStatus: CallProcessingStatus.outgoingOfferPreparing,
    );
    final dead = _makeCall(callId: 'dead', processingStatus: CallProcessingStatus.connected);
    final state = CallState(activeCalls: [inFlight, dead]);
    expect(state.callsToTerminate({}), [dead]);
  });

  // ---------------------------------------------------------------------------
  // ActiveCall - local ringback vs early media
  // ---------------------------------------------------------------------------

  test('ActiveCall.shouldPlayLocalRingback: an outgoing call not answered with no audio from the network', () {
    final outgoing = _makeCall(direction: CallDirection.outgoing);
    expect(outgoing.earlyMedia, isFalse);
    for (final (name, call, plays) in [
      ('nothing from the network yet', outgoing, true),
      ('an incoming call has its own ringtone', _makeCall(direction: CallDirection.incoming), false),
      ('the network sends its own audio', outgoing.copyWith(earlyMedia: true), false),
      (
        'a ringing answer after the network audio',
        _makeCall(
          direction: CallDirection.outgoing,
          processingStatus: CallProcessingStatus.outgoingOfferSent,
        ).copyWith(earlyMedia: true).copyWith(processingStatus: CallProcessingStatus.outgoingRinging),
        false,
      ),
      ('answered', _makeCall(direction: CallDirection.outgoing, acceptedTime: DateTime(2024)), false),
      ('ended', _makeCall(direction: CallDirection.outgoing, hungUpTime: DateTime(2024)), false),
    ]) {
      expect(call.shouldPlayLocalRingback, plays, reason: name);
    }
  });

  // ---------------------------------------------------------------------------
  // CallState - calling somebody into the conversation
  // ---------------------------------------------------------------------------

  group('CallState.addParticipantAvailability', () {
    final answered = DateTime(2024);

    AddParticipantAvailability ofCall(CallState state, {bool enabled = true, String? anchorCallId = 'b'}) =>
        state.addParticipantAvailability(isConferenceEnabled: enabled, anchorCallId: anchorCallId);

    test('is hidden, available, unavailable or out of lines as the call and its lines say', () {
      final b = _makeCall(callId: 'b', acceptedTime: answered);
      for (final (name, state, enabled, anchor, availability) in [
        (
          'a server that builds no rooms',
          CallState(linesCount: 2, activeCalls: [b]),
          false,
          'b',
          AddParticipantAvailability.hidden,
        ),
        (
          'an answered audio call with a free line',
          CallState(linesCount: 2, activeCalls: [b]),
          true,
          'b',
          AddParticipantAvailability.available,
        ),
        (
          'no call to bring anybody into',
          CallState(linesCount: 2, activeCalls: [b]),
          true,
          null,
          AddParticipantAvailability.unavailable,
        ),
        (
          'every main line taken',
          CallState(
            linesCount: 2,
            activeCalls: [
              b,
              _makeCall(callId: 'd', line: 1, acceptedTime: answered, held: true),
            ],
          ),
          true,
          'b',
          AddParticipantAvailability.noFreeLine,
        ),
        (
          'a guest-line call takes no main line',
          CallState(
            linesCount: 2,
            activeCalls: [
              b,
              _makeCall(callId: 'g', line: null, acceptedTime: answered),
            ],
          ),
          true,
          'b',
          AddParticipantAvailability.available,
        ),
        (
          'another linked call under way',
          CallState(
            linesCount: 3,
            activeCalls: [b],
            linkedCall: const LinkedCall(callId: 'c', anchorCallId: 'b', purpose: LinkedCallPurpose.attendedTransfer),
          ),
          true,
          'b',
          AddParticipantAvailability.unavailable,
        ),
      ]) {
        expect(
          ofCall(state, enabled: enabled, anchorCallId: anchor),
          availability,
          reason: name,
        );
      }
    });

    for (final (name, call) in [
      ('a call not answered yet', _makeCall(callId: 'b', processingStatus: CallProcessingStatus.outgoingRinging)),
      ('a video call', _makeCall(callId: 'b', acceptedTime: DateTime(2024), video: true)),
      ('a call on the guest line', _makeCall(callId: 'b', acceptedTime: DateTime(2024), line: null)),
      (
        'a call being transferred',
        _makeCall(callId: 'b', acceptedTime: DateTime(2024), transfer: const Transfer.blindTransferInitiated()),
      ),
      ('a call that is ending', _makeCall(callId: 'b', acceptedTime: DateTime(2024), hungUpTime: DateTime(2024))),
    ]) {
      test('is unavailable for $name', () {
        final state = CallState(linesCount: 2, activeCalls: [call]);
        expect(ofCall(state), AddParticipantAvailability.unavailable);
      });
    }

    test('a leg brings somebody into the room; a call next to the room or a room still assembling does not', () {
      final a = _makeCall(callId: 'a', acceptedTime: answered);
      final b = _makeCall(callId: 'b', line: 1, acceptedTime: answered);
      final state = CallState(
        linesCount: 4,
        activeCalls: [
          a,
          b,
          _makeCall(callId: 'd', line: 2, acceptedTime: answered),
        ],
        conference: const ConferenceState(phase: ConferencePhase.active, legs: {'a': 0, 'b': 1}),
      );
      expect(ofCall(state, anchorCallId: 'a'), AddParticipantAvailability.available);
      expect(ofCall(state, anchorCallId: 'd'), AddParticipantAvailability.unavailable);

      final assembling = CallState(
        linesCount: 3,
        activeCalls: [a, b],
        conference: const ConferenceState(phase: ConferencePhase.assembling, legs: {'a': 0, 'b': 1}),
      );
      expect(ofCall(assembling, anchorCallId: 'a'), AddParticipantAvailability.unavailable);
    });

    test('asking does not move the line rotation', () {
      CallState.lastUsedLine = 0;
      final state = CallState(
        linesCount: 3,
        activeCalls: [_makeCall(callId: 'b', acceptedTime: answered)],
      );
      ofCall(state);
      expect(CallState.lastUsedLine, 0);
    });
  });

  group('CallState.canLinkCallTo', () {
    test('a leg of the room can have a call placed to join it, and none to consult', () {
      final answered = DateTime(2024);
      final state = CallState(
        linesCount: 3,
        activeCalls: [
          _makeCall(callId: 'a', acceptedTime: answered),
          _makeCall(callId: 'b', line: 1, acceptedTime: answered),
        ],
        conference: const ConferenceState(phase: ConferencePhase.active, legs: {'a': 0, 'b': 1}),
      );
      expect(state.canLinkCallTo('a', purpose: LinkedCallPurpose.join, isConferenceEnabled: true), isTrue);
      expect(state.canLinkCallTo('a', purpose: LinkedCallPurpose.join, isConferenceEnabled: false), isFalse);
      expect(state.canLinkCallTo('a', purpose: LinkedCallPurpose.attendedTransfer, isConferenceEnabled: true), isFalse);
    });

    test('a video call can have a consultation placed for it, and no call placed to join it', () {
      final state = CallState(
        linesCount: 3,
        activeCalls: [_makeCall(callId: 'a', video: true, acceptedTime: DateTime(2024))],
      );
      expect(state.canLinkCallTo('a', purpose: LinkedCallPurpose.attendedTransfer, isConferenceEnabled: true), isTrue);
      expect(state.canLinkCallTo('a', purpose: LinkedCallPurpose.join, isConferenceEnabled: true), isFalse);
    });
  });

  group('CallState.handOverFor', () {
    final held = _makeCall(callId: 'b', line: 0, held: true, acceptedTime: DateTime(2024));
    final live = _makeCall(callId: 'c', line: 1, acceptedTime: DateTime(2024));

    // Each entry as `listed: referrer -> replace`, the calls by id.
    List<String>? entries(CallState state, String focused) => state
        .handOverFor(focused)
        ?.entries
        .map((e) => '${e.listedCall.callId}: ${e.referrerCall.callId} -> ${e.replacedCall.callId}')
        .toList();

    test('two calls placed separately: the held one goes to the live one on screen', () {
      expect(entries(CallState(linesCount: 3, activeCalls: [held, live]), 'c'), ['b: b -> c']);
    });

    test('a held call on screen lists the live call, and is the one handed over to it', () {
      // The pair is the person's pick either way; the held call is handed
      // over, as in an attended transfer.
      expect(entries(CallState(linesCount: 3, activeCalls: [held, live]), 'b'), ['c: b -> c']);
    });

    test('a held call on screen lists every other call, live or held', () {
      final other = _makeCall(callId: 'd', line: 2, held: true, acceptedTime: DateTime(2024));
      expect(entries(CallState(linesCount: 3, activeCalls: [held, other, live]), 'b'), ['d: b -> d', 'c: b -> c']);
    });

    test('two held calls and no live one: either connects with the other', () {
      final other = _makeCall(callId: 'd', line: 2, held: true, acceptedTime: DateTime(2024));
      expect(entries(CallState(linesCount: 3, activeCalls: [held, other]), 'b'), ['d: b -> d']);
      expect(entries(CallState(linesCount: 3, activeCalls: [held, other]), 'd'), ['b: d -> b']);
    });

    test('a held call that cannot be handed over is not listed', () {
      // Each would send a transfer the server refuses, or a second one of a
      // call already being handed over.
      final cases = {
        'no line': held.copyWith(line: null),
        'in a transfer': held.copyWith(transfer: const Transfer.blindTransferInitiated()),
        'hung up': held.copyWith(hungUpTime: DateTime(2024)),
        'disconnecting': held.copyWith(processingStatus: CallProcessingStatus.disconnecting),
        'never answered': _makeCall(callId: 'b', line: 0, held: true, direction: CallDirection.outgoing),
      };
      for (final MapEntry(key: why, value: call) in cases.entries) {
        expect(CallState(linesCount: 3, activeCalls: [call, live]).handOverFor('c'), isNull, reason: why);
        expect(CallState(linesCount: 3, activeCalls: [call, live]).handOverFor('b'), isNull, reason: '$why, on screen');
      }
    });

    test('a call on screen that cannot take one offers none', () {
      expect(CallState(linesCount: 3, activeCalls: [held, live.copyWith(line: null)]).handOverFor('c'), isNull);
    });

    test('video calls are handed over as audio ones are', () {
      // Only a call placed for another one is audio only; a transfer joins no
      // room and places no call of its own.
      final state = CallState(linesCount: 3, activeCalls: [held.copyWith(video: true), live.copyWith(video: true)]);
      expect(entries(state, 'c'), ['b: b -> c']);
      expect(entries(state, 'b'), ['c: b -> c']);
    });

    test('with an attended transfer linked only the call it was started for is listed', () {
      final other = _makeCall(callId: 'd', line: 2, held: true, acceptedTime: DateTime(2024));
      const link = LinkedCall(callId: 'c', anchorCallId: 'b', purpose: LinkedCallPurpose.attendedTransfer);
      final state = CallState(linesCount: 3, activeCalls: [held, other, live], linkedCall: link);
      expect(entries(state, 'b'), ['b: b -> c']);
      expect(entries(state, 'c'), ['b: b -> c']);
    });

    test('a call placed to join keeps the held calls out', () {
      const link = LinkedCall(callId: 'c', anchorCallId: 'b', purpose: LinkedCallPurpose.join);
      expect(CallState(linesCount: 3, activeCalls: [held, live], linkedCall: link).handOverFor('c'), isNull);
    });

    test('a leg of the room is neither listed nor handed to', () {
      final state = CallState(
        linesCount: 3,
        activeCalls: [held, live],
        conference: const ConferenceState(phase: ConferencePhase.active, legs: {'b': 0}),
      );
      expect(state.handOverFor('c'), isNull);
      expect(state.handOverFor('b'), isNull);
    });
  });
}

class FakeStream extends Fake implements MediaStream {
  FakeStream(this.id);

  @override
  final String id;
}
