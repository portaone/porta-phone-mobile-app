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

// ---------------------------------------------------------------------------
// ActiveCall — direction
// ---------------------------------------------------------------------------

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
      expect(state.isInvitedToRoom('b'), isTrue);
      expect(state.isInvitedToRoom('a'), isFalse);
    });

    test('the main screen is the presenter\'s, else any received', () {
      final first = ParticipantCamera(stream: FakeStream('s3'), trackId: 't3');
      final second = ParticipantCamera(stream: FakeStream('s4'), trackId: 't4');
      expect(room.copyWith(screens: {3: first, 4: second}, presenter: 4).mainScreen, second);
      expect(room.copyWith(screens: {3: first}, presenter: 1).mainScreen, first, reason: 'the host presents himself');
      expect(room.mainScreen, isNull);
    });
  });

  group('CallState.joinsRoom', () {
    test('is the call placed by the link to join the room', () {
      const state = CallState(
        linkedCall: LinkedCall(callId: 'new', anchorCallId: 'leg', purpose: LinkedCallPurpose.join),
      );

      expect(state.joinsRoom('new'), isTrue);
      expect(state.joinsRoom('leg'), isFalse, reason: 'the anchor is not the call placed');
    });

    test('is no call placed by a link for another purpose', () {
      for (final purpose in LinkedCallPurpose.values.where((p) => p != LinkedCallPurpose.join)) {
        final state = CallState(
          linkedCall: LinkedCall(callId: 'new', anchorCallId: 'leg', purpose: purpose),
        );

        expect(state.joinsRoom('new'), isFalse, reason: purpose.name);
      }
    });

    test('is no call without a link', () {
      expect(const CallState().joinsRoom('new'), isFalse);
    });
  });

  group('ActiveCall.isIncoming / isOutgoing', () {
    test('isIncoming is true for incoming direction', () {
      final call = _makeCall(direction: CallDirection.incoming);
      expect(call.isIncoming, isTrue);
      expect(call.isOutgoing, isFalse);
    });

    test('isOutgoing is true for outgoing direction', () {
      final call = _makeCall(direction: CallDirection.outgoing);
      expect(call.isOutgoing, isTrue);
      expect(call.isIncoming, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCall — acceptance / hangup state
  // ---------------------------------------------------------------------------

  group('ActiveCall.wasAccepted / wasHungUp', () {
    test('wasAccepted is false before answer', () {
      final call = _makeCall(acceptedTime: null);
      expect(call.wasAccepted, isFalse);
    });

    test('wasAccepted is true after answer', () {
      final call = _makeCall(acceptedTime: DateTime(2024));
      expect(call.wasAccepted, isTrue);
    });

    test('wasHungUp is false while call is active', () {
      final call = _makeCall(hungUpTime: null);
      expect(call.wasHungUp, isFalse);
    });

    test('wasHungUp is true after hangup', () {
      final call = _makeCall(hungUpTime: DateTime(2024));
      expect(call.wasHungUp, isTrue);
    });

    test('a new incoming call has neither accepted nor hung-up timestamps', () {
      final call = _makeCall(processingStatus: CallProcessingStatus.incomingFromOffer);
      expect(call.wasAccepted, isFalse);
      expect(call.wasHungUp, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCall — video / camera state
  // ---------------------------------------------------------------------------

  group('ActiveCall.isCameraActive', () {
    test('is false for voice call (video = false, no stream)', () {
      final call = _makeCall(video: false);
      expect(call.isCameraActive, isFalse);
    });

    test('is false for video call without a local video track', () {
      // localStream is null — hasLocalVideoTrack returns false
      final call = _makeCall(video: true);
      expect(call.hasLocalVideoTrack, isFalse);
      expect(call.isCameraActive, isFalse);
    });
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

  // ---------------------------------------------------------------------------
  // ActiveCall — mute / hold flags
  // ---------------------------------------------------------------------------

  group('ActiveCall.muted / held', () {
    test('fresh call is not muted and not held', () {
      final call = _makeCall();
      expect(call.muted, isFalse);
      expect(call.held, isFalse);
    });

    test('muted call is reflected in the flag', () {
      final call = _makeCall(muted: true);
      expect(call.muted, isTrue);
    });

    test('held call is reflected in the flag', () {
      final call = _makeCall(held: true);
      expect(call.held, isTrue);
    });

    test('muted and held can be true simultaneously', () {
      final call = _makeCall(muted: true, held: true);
      expect(call.muted, isTrue);
      expect(call.held, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCall — processing status lifecycle: incoming flow
  // ---------------------------------------------------------------------------

  group('ActiveCall incoming lifecycle statuses', () {
    final incomingStates = [
      CallProcessingStatus.incomingFromPush,
      CallProcessingStatus.incomingFromOffer,
      CallProcessingStatus.incomingSubmittedAnswer,
      CallProcessingStatus.incomingPerformingStarted,
      CallProcessingStatus.incomingInitializingMedia,
      CallProcessingStatus.incomingAnswering,
    ];

    for (final status in incomingStates) {
      test('status $status is considered pre-connected (not connected)', () {
        final call = _makeCall(processingStatus: status);
        expect(call.processingStatus, equals(status));
        expect(call.processingStatus == CallProcessingStatus.connected, isFalse);
      });
    }

    test('connected status is set after answer exchange', () {
      final call = _makeCall(processingStatus: CallProcessingStatus.connected);
      expect(call.processingStatus, CallProcessingStatus.connected);
    });

    test('disconnecting status signals teardown phase', () {
      final call = _makeCall(processingStatus: CallProcessingStatus.disconnecting);
      expect(call.processingStatus, CallProcessingStatus.disconnecting);
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCall — processing status lifecycle: outgoing flow
  // ---------------------------------------------------------------------------

  group('ActiveCall outgoing lifecycle statuses', () {
    final outgoingStates = [
      CallProcessingStatus.outgoingCreated,
      CallProcessingStatus.outgoingCreatedFromRefer,
      CallProcessingStatus.outgoingConnectingToSignaling,
      CallProcessingStatus.outgoingInitializingMedia,
      CallProcessingStatus.outgoingOfferPreparing,
      CallProcessingStatus.outgoingOfferSent,
      CallProcessingStatus.outgoingRinging,
    ];

    for (final status in outgoingStates) {
      test('status $status is considered pre-connected (not connected)', () {
        final call = _makeCall(direction: CallDirection.outgoing, processingStatus: status);
        expect(call.processingStatus, equals(status));
        expect(call.processingStatus == CallProcessingStatus.connected, isFalse);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // CallProcessingStatus.hasPeerConnectionReady
  // ---------------------------------------------------------------------------

  group('CallProcessingStatus.hasPeerConnectionReady', () {
    const readyStates = {
      CallProcessingStatus.outgoingOfferSent,
      CallProcessingStatus.outgoingRinging,
      CallProcessingStatus.connected,
    };

    for (final status in CallProcessingStatus.values) {
      test('$status → ${readyStates.contains(status)}', () {
        expect(status.hasPeerConnectionReady, readyStates.contains(status));
      });
    }
  });

  // ---------------------------------------------------------------------------
  // Transfer state machine
  // ---------------------------------------------------------------------------

  group('Transfer state machine', () {
    test('BlindTransferInitiated marks the intent to transfer', () {
      final call = _makeCall(transfer: const Transfer.blindTransferInitiated());
      expect(call.transfer, isA<BlindTransferInitiated>());
    });

    test('BlindTransferTransferSubmitted holds the target number', () {
      final call = _makeCall(transfer: const Transfer.blindTransferTransferSubmitted(toNumber: '+1234567890'));
      final transfer = call.transfer as BlindTransferTransferSubmitted;
      expect(transfer.toNumber, '+1234567890');
    });

    test('AttendedTransferTransferSubmitted holds the replace call id', () {
      final call = _makeCall(transfer: const Transfer.attendedTransferTransferSubmitted(replaceCallId: 'replace-1'));
      final transfer = call.transfer as AttendedTransferTransferSubmitted;
      expect(transfer.replaceCallId, 'replace-1');
    });

    test('Transfering distinguishes blind vs attended origin', () {
      final blind = _makeCall(
        transfer: const Transfer.transfering(fromAttendedTransfer: false, fromBlindTransfer: true),
      );
      final attended = _makeCall(
        transfer: const Transfer.transfering(fromAttendedTransfer: true, fromBlindTransfer: false),
      );

      expect((blind.transfer as Transfering).fromBlindTransfer, isTrue);
      expect((attended.transfer as Transfering).fromAttendedTransfer, isTrue);
    });

    test('AttendedTransferConfirmationRequested carries refer metadata', () {
      const transfer = Transfer.attendedTransferConfirmationRequested(
        referId: 'ref-1',
        referTo: '+380991111111',
        referredBy: '+380992222222',
      );
      final call = _makeCall(transfer: transfer);
      final t = call.transfer as AttendedTransferConfirmationRequested;
      expect(t.referId, 'ref-1');
      expect(t.referTo, '+380991111111');
      expect(t.referredBy, '+380992222222');
    });

    test('InviteToAttendedTransfer carries replace and referredBy info', () {
      const transfer = Transfer.inviteToAttendedTransfer(replaceCallId: 'replace-1', referredBy: '+380993333333');
      final call = _makeCall(transfer: transfer);
      final t = call.transfer as InviteToAttendedTransfer;
      expect(t.replaceCallId, 'replace-1');
      expect(t.referredBy, '+380993333333');
    });

    test('call without transfer has null transfer field', () {
      final call = _makeCall();
      expect(call.transfer, isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCallIterableExtension — current
  // ---------------------------------------------------------------------------

  group('ActiveCallIterableExtension.current', () {
    test('returns the only call when one call exists', () {
      final call = _makeCall(callId: 'c1');
      expect([call].current, same(call));
    });

    test('returns the last non-held call when multiple calls exist', () {
      final held = _makeCall(callId: 'c1', held: true);
      final active = _makeCall(callId: 'c2', held: false);
      expect([held, active].current, same(active));
    });

    test('returns the last call when all calls are held', () {
      final hold1 = _makeCall(callId: 'c1', held: true);
      final hold2 = _makeCall(callId: 'c2', held: true);
      expect([hold1, hold2].current, same(hold2));
    });

    test('ignores earlier active calls and returns last non-held', () {
      final active1 = _makeCall(callId: 'c1', held: false);
      final active2 = _makeCall(callId: 'c2', held: false);
      // last non-held is active2
      expect([active1, active2].current, same(active2));
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCallIterableExtension — nonCurrent
  // ---------------------------------------------------------------------------

  group('ActiveCallIterableExtension.nonCurrent', () {
    test('returns empty list for a single call', () {
      final call = _makeCall(callId: 'c1');
      expect([call].nonCurrent, isEmpty);
    });

    test('returns all calls except current', () {
      final held = _makeCall(callId: 'c1', held: true);
      final active = _makeCall(callId: 'c2', held: false);
      expect([held, active].nonCurrent, equals([held]));
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCallIterableExtension — blindTransferInitiated
  // ---------------------------------------------------------------------------

  group('ActiveCallIterableExtension.blindTransferInitiated', () {
    test('returns null when no call has BlindTransferInitiated', () {
      final calls = [_makeCall(callId: 'c1'), _makeCall(callId: 'c2')];
      expect(calls.blindTransferInitiated, isNull);
    });

    test('returns the call with BlindTransferInitiated transfer', () {
      final regular = _makeCall(callId: 'c1');
      final withTransfer = _makeCall(callId: 'c2', transfer: const Transfer.blindTransferInitiated());
      final calls = [regular, withTransfer];
      expect(calls.blindTransferInitiated, same(withTransfer));
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCallIterableExtension — toolbar status aggregation
  // ---------------------------------------------------------------------------

  group('ActiveCallIterableExtension.worstNetworkQuality', () {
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

    test('null when every stream is healthy', () {
      expect([_makeCall(callId: 'c1'), _makeCall(callId: 'c2')].worstNetworkQuality, isNull);
    });

    test('picks the higher severity across calls', () {
      final calls = [
        _makeCall(callId: 'c1').copyWith(networkQuality: mild),
        _makeCall(callId: 'c2').copyWith(networkQuality: severe),
      ];
      expect(calls.worstNetworkQuality, severe);
    });

    test('an active warning beats a recovered confirmation', () {
      final calls = [
        _makeCall(callId: 'c1').copyWith(networkQuality: recovered),
        _makeCall(callId: 'c2').copyWith(networkQuality: mild),
      ];
      expect(calls.worstNetworkQuality, mild);
    });

    test('a recovered confirmation still surfaces when it is the only signal', () {
      final calls = [_makeCall(callId: 'c1').copyWith(networkQuality: recovered), _makeCall(callId: 'c2')];
      expect(calls.worstNetworkQuality, recovered);
    });
  });

  group('ActiveCallIterableExtension.firstIceConnectionIssue', () {
    test('null when no call has a media failure', () {
      expect([_makeCall(callId: 'c1')].firstIceConnectionIssue, isNull);
    });

    test('returns the first failure across calls', () {
      final calls = [
        _makeCall(callId: 'c1'),
        _makeCall(callId: 'c2').copyWith(iceConnectionIssue: IceConnectionIssue.iceFail),
      ];
      expect(calls.firstIceConnectionIssue, IceConnectionIssue.iceFail);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — focusedCall (list-based call screen foundation)
  // ---------------------------------------------------------------------------

  group('CallState.focusedCall', () {
    test('returns null when there are no active calls', () {
      const state = CallState();
      expect(state.focusedCall, isNull);
    });

    test('falls back to current when no explicit selection', () {
      final held = _makeCall(callId: 'held', held: true);
      final active = _makeCall(callId: 'active', held: false);
      final state = CallState(activeCalls: [held, active]);
      // selectedCallId is null -> mirrors activeCalls.current (last non-held).
      expect(state.selectedCallId, isNull);
      expect(state.focusedCall?.callId, 'active');
    });

    test('returns the explicitly selected call', () {
      final held = _makeCall(callId: 'held', held: true);
      final active = _makeCall(callId: 'active', held: false);
      final state = CallState(activeCalls: [held, active], selectedCallId: 'held');
      // Selection wins over the derived current.
      expect(state.focusedCall?.callId, 'held');
    });

    test('falls back to current when the selected id no longer maps to a call', () {
      final active = _makeCall(callId: 'active', held: false);
      final state = CallState(activeCalls: [active], selectedCallId: 'gone');
      expect(state.focusedCall?.callId, 'active');
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — copyWithSelectedCall
  // ---------------------------------------------------------------------------

  group('CallState.copyWithSelectedCall', () {
    test('sets selectedCallId when the call exists', () {
      final c1 = _makeCall(callId: 'c1');
      final c2 = _makeCall(callId: 'c2');
      final state = CallState(activeCalls: [c1, c2]);
      final next = state.copyWithSelectedCall('c2');
      expect(next.selectedCallId, 'c2');
      expect(next.focusedCall?.callId, 'c2');
    });

    test('leaves state unchanged for an unknown call id', () {
      final c1 = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [c1]);
      final next = state.copyWithSelectedCall('ghost');
      expect(next.selectedCallId, isNull);
      expect(next, same(state));
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — copyWithPopActiveCall clears a dangling selection
  // ---------------------------------------------------------------------------

  group('CallState.connectedCalls', () {
    test('holds only the calls whose media is up', () {
      final up = _makeCall(callId: 'up');
      final ringing = _makeCall(callId: 'ringing', processingStatus: CallProcessingStatus.incomingFromOffer);
      final ending = _makeCall(callId: 'ending', processingStatus: CallProcessingStatus.disconnecting);
      final state = CallState(activeCalls: [ringing, up, ending]);

      expect(state.connectedCalls.map((call) => call.callId), ['up']);
    });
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

  // ---------------------------------------------------------------------------
  // Combined-action plans
  //
  // The single intents (answeredEndingOthers / answeredHoldingOthers /
  // resumedHoldingOthers)
  // dispatch exactly these ordered primitive events. The state layer only
  // supplies the other-call ids (CallState.otherCallIds); the plans live on the
  // event layer (CallControlEvent). This pins the semantics the call screen
  // used to synthesize with per-call loops.
  // ---------------------------------------------------------------------------

  group('CallState.otherCallIds', () {
    test('returns every other call id in list order', () {
      final held = _makeCall(callId: 'held', held: true, acceptedTime: DateTime(2024));
      final active = _makeCall(callId: 'active', acceptedTime: DateTime(2024));
      final incoming = _makeCall(callId: 'incoming', processingStatus: CallProcessingStatus.incomingFromOffer);
      final state = CallState(activeCalls: [held, active, incoming]);

      expect(state.otherCallIds('incoming'), ['held', 'active']);
    });

    test('returns empty when the target is the only call', () {
      final state = CallState(activeCalls: [_makeCall(callId: 'incoming')]);
      expect(state.otherCallIds('incoming'), isEmpty);
    });
  });

  group('CallState with a conference room', () {
    // Scenario: two calls merged into a room, a third call held outside it.
    // The legs are what the user is in: no plan holds or resumes them.
    final legA = _makeCall(callId: 'leg-a', line: 0, acceptedTime: DateTime(2024));
    final legB = _makeCall(callId: 'leg-b', line: 1, acceptedTime: DateTime(2024));
    final outside = _makeCall(callId: 'outside', line: 2, held: true, acceptedTime: DateTime(2024));
    const room = ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'leg-a': 0, 'leg-b': 1});
    final state = CallState(activeCalls: [legA, legB, outside], conference: room);

    test('membership is derived from the room, not the call', () {
      expect(state.isConferenced('leg-a'), isTrue);
      expect(state.isConferenced('outside'), isFalse);
      expect(state.conferencedCallIds, ['leg-a', 'leg-b']);
    });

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

    test('mergeableLegs names each asked-for call by its line, and skips the rest', () {
      final ringing = _makeCall(callId: 'ringing', line: 4, processingStatus: CallProcessingStatus.incomingFromOffer);
      final another = _makeCall(callId: 'another', line: 6, acceptedTime: DateTime(2024));
      final s = state.copyWith(activeCalls: [legA, legB, outside, ringing, another]);

      expect(s.mergeableLegs(['outside', 'another', 'ringing', 'leg-a', 'gone']), {'outside': 2, 'another': 6});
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

  group('CallControlEvent.answerEndingOthersPlan', () {
    test('ends every other call (in given order) as the user, then answers the target', () {
      expect(CallControlEvent.answerEndingOthersPlan('incoming', ['held', 'active']), const [
        CallControlEvent.ended('held', endedBy: CallkeepEndedBy.user),
        CallControlEvent.ended('active', endedBy: CallkeepEndedBy.user),
        CallControlEvent.answered('incoming'),
      ]);
    });

    test('only answers when there are no other calls', () {
      expect(CallControlEvent.answerEndingOthersPlan('incoming', []), const [CallControlEvent.answered('incoming')]);
    });
  });

  group('CallControlEvent.answerHoldingOthersPlan', () {
    test('holds every other call (in given order), then answers the target', () {
      expect(CallControlEvent.answerHoldingOthersPlan('incoming', ['active']), const [
        CallControlEvent.setHeld('active', true),
        CallControlEvent.answered('incoming'),
      ]);
    });

    test('only answers when there are no other calls', () {
      expect(CallControlEvent.answerHoldingOthersPlan('incoming', []), const [CallControlEvent.answered('incoming')]);
    });
  });

  group('CallControlEvent.resumeHoldingOthersPlan', () {
    test('holds the live others first, then resumes the target', () {
      expect(CallControlEvent.resumeHoldingOthersPlan('held', ['active']), const [
        CallControlEvent.setHeld('active', true),
        CallControlEvent.setHeld('held', false),
      ]);
    });

    test('just resumes when nothing else is live', () {
      expect(CallControlEvent.resumeHoldingOthersPlan('held', []), const [CallControlEvent.setHeld('held', false)]);
    });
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

  group('CallControlEvent.answerFocused', () {
    test('holds the others when at least one is answered', () {
      final event = CallControlEvent.answerFocused('incoming', hasHoldableOthers: true, hasNonRingingOthers: true);
      expect(event, const CallControlEvent.answeredHoldingOthers('incoming'));
    });

    test('ends the others when none can be held but some exist', () {
      final event = CallControlEvent.answerFocused('incoming', hasHoldableOthers: false, hasNonRingingOthers: true);
      expect(event, const CallControlEvent.answeredEndingOthers('incoming'));
    });

    test('plain answer when there is nothing else to affect', () {
      final event = CallControlEvent.answerFocused('incoming', hasHoldableOthers: false, hasNonRingingOthers: false);
      expect(event, const CallControlEvent.answered('incoming'));
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — display
  // ---------------------------------------------------------------------------

  group('CallState.display', () {
    test('none — no active calls and minimized is null', () {
      const state = CallState();
      expect(state.display, CallDisplay.none);
    });

    test('noneScreen — no active calls and minimized is false (call screen visible but empty)', () {
      const state = CallState(minimized: false);
      expect(state.display, CallDisplay.noneScreen);
    });

    test('screen — active calls and minimized is not true', () {
      final call = _makeCall();
      final state = CallState(activeCalls: [call]);
      expect(state.display, CallDisplay.screen);
    });

    test('overlay — active calls and minimized is true', () {
      final call = _makeCall();
      final state = CallState(activeCalls: [call], minimized: true);
      expect(state.display, CallDisplay.overlay);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — isActive
  // ---------------------------------------------------------------------------

  group('CallState.isActive', () {
    test('false when no calls', () {
      const state = CallState();
      expect(state.isActive, isFalse);
    });

    test('true when at least one call is present', () {
      final state = CallState(activeCalls: [_makeCall()]);
      expect(state.isActive, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — isVoiceChat
  // ---------------------------------------------------------------------------

  group('CallState.isVoiceChat', () {
    test('true when current call is audio-only', () {
      final state = CallState(activeCalls: [_makeCall(video: false)]);
      expect(state.isVoiceChat, isTrue);
    });

    test('false when current call is a video call', () {
      final state = CallState(activeCalls: [_makeCall(video: true)]);
      expect(state.isVoiceChat, isFalse);
    });

    test('true when active call is held (voice) and the non-held current is voice', () {
      final held = _makeCall(callId: 'c1', video: false, held: true);
      final active = _makeCall(callId: 'c2', video: false, held: false);
      final state = CallState(activeCalls: [held, active]);
      expect(state.isVoiceChat, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — shouldListenToProximity
  // ---------------------------------------------------------------------------

  group('CallState.shouldListenToProximity', () {
    test('true when active voice call and not minimized', () {
      final state = CallState(activeCalls: [_makeCall(video: false)]);
      expect(state.shouldListenToProximity, isTrue);
    });

    test('false when no active calls', () {
      const state = CallState();
      expect(state.shouldListenToProximity, isFalse);
    });

    test('false when call is a video call', () {
      final state = CallState(activeCalls: [_makeCall(video: true)]);
      expect(state.shouldListenToProximity, isFalse);
    });

    test('true for a voice call whose screen is minimized (overlay)', () {
      final state = CallState(activeCalls: [_makeCall(video: false)], minimized: true);
      expect(state.shouldListenToProximity, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — isBlingTransferInitiated
  // ---------------------------------------------------------------------------

  group('CallState.isBlingTransferInitiated', () {
    test('false when no call has a blind transfer initiated', () {
      final state = CallState(activeCalls: [_makeCall()]);
      expect(state.isBlingTransferInitiated, isFalse);
    });

    test('true when at least one call has BlindTransferInitiated', () {
      final call = _makeCall(transfer: const Transfer.blindTransferInitiated());
      final state = CallState(activeCalls: [call]);
      expect(state.isBlingTransferInitiated, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — retrieveIdleLine
  // ---------------------------------------------------------------------------

  group('CallState.retrieveIdleLine', () {
    test('returns null when linesCount is 0', () {
      const state = CallState(linesCount: 0);
      expect(state.retrieveIdleLine(), isNull);
    });

    test('returns line 0 when two lines configured and none busy', () {
      const state = CallState(linesCount: 2);
      expect(state.retrieveIdleLine(), 0);
    });

    test('returns line 1 when line 0 is occupied', () {
      final call = _makeCall(line: 0);
      final state = CallState(linesCount: 2, activeCalls: [call]);
      expect(state.retrieveIdleLine(), 1);
    });

    test('returns null when all lines are occupied', () {
      final call0 = _makeCall(callId: 'c0', line: 0);
      final call1 = _makeCall(callId: 'c1', line: 1);
      final state = CallState(linesCount: 2, activeCalls: [call0, call1]);
      expect(state.retrieveIdleLine(), isNull);
    });

    test('ignores null-line calls (guest calls) when computing idle lines', () {
      // Guest calls use null line — they should not block numbered lines.
      final guest = _makeCall(callId: 'guest', line: null);
      final state = CallState(linesCount: 1, activeCalls: [guest]);
      expect(state.retrieveIdleLine(), 0);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — retrieveActiveCall
  // ---------------------------------------------------------------------------

  group('CallState.retrieveActiveCall', () {
    test('returns null for an unknown callId', () {
      const state = CallState();
      expect(state.retrieveActiveCall('nonexistent'), isNull);
    });

    test('returns the matching call', () {
      final call = _makeCall(callId: 'target');
      final state = CallState(
        activeCalls: [
          _makeCall(callId: 'other'),
          call,
        ],
      );
      expect(state.retrieveActiveCall('target'), same(call));
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — copyWithPushActiveCall
  // ---------------------------------------------------------------------------

  group('CallState.copyWithPushActiveCall', () {
    test('appends the call to an empty list', () {
      const state = CallState();
      final call = _makeCall();
      final next = state.copyWithPushActiveCall(call);
      expect(next.activeCalls, [call]);
    });

    test('appends to an existing list without mutating the original', () {
      final existing = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [existing]);
      final incoming = _makeCall(callId: 'c2');
      final next = state.copyWithPushActiveCall(incoming);

      expect(next.activeCalls.length, 2);
      expect(state.activeCalls.length, 1); // original unchanged
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — copyWithPopActiveCall
  // ---------------------------------------------------------------------------

  group('CallState.copyWithPopActiveCall', () {
    test('removes the call with the given id', () {
      final call = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [call]);
      final next = state.copyWithPopActiveCall('c1');
      expect(next.activeCalls, isEmpty);
    });

    test('resets minimized to null when last call is removed', () {
      final call = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [call], minimized: false);
      final next = state.copyWithPopActiveCall('c1');
      expect(next.minimized, isNull);
    });

    test('preserves minimized when other calls still remain', () {
      final c1 = _makeCall(callId: 'c1');
      final c2 = _makeCall(callId: 'c2');
      final state = CallState(activeCalls: [c1, c2], minimized: false);
      final next = state.copyWithPopActiveCall('c1');
      expect(next.activeCalls, [c2]);
      expect(next.minimized, false);
    });

    test('does nothing when callId does not match any call', () {
      final call = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [call]);
      final next = state.copyWithPopActiveCall('ghost');
      expect(next.activeCalls, [call]);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — copyWithMappedActiveCall
  // ---------------------------------------------------------------------------

  group('CallState.copyWithMappedActiveCall', () {
    test('applies the mapper to the matching call only', () {
      final c1 = _makeCall(callId: 'c1', muted: false);
      final c2 = _makeCall(callId: 'c2', muted: false);
      final state = CallState(activeCalls: [c1, c2]);

      final next = state.copyWithMappedActiveCall('c1', (c) => c.copyWith(muted: true));

      final updated = next.activeCalls.firstWhere((c) => c.callId == 'c1');
      final untouched = next.activeCalls.firstWhere((c) => c.callId == 'c2');

      expect(updated.muted, isTrue);
      expect(untouched.muted, isFalse);
    });

    test('does not change the list when callId is not found', () {
      final c1 = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [c1]);
      final next = state.copyWithMappedActiveCall('ghost', (c) => c.copyWith(muted: true));
      expect(next.activeCalls.first.muted, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — copyWithMappedActiveCalls
  // ---------------------------------------------------------------------------

  group('CallState.copyWithMappedActiveCalls', () {
    test('applies the mapper to every call', () {
      final c1 = _makeCall(callId: 'c1', muted: false);
      final c2 = _makeCall(callId: 'c2', muted: false);
      final state = CallState(activeCalls: [c1, c2]);

      final next = state.copyWithMappedActiveCalls((c) => c.copyWith(muted: true));

      expect(next.activeCalls.every((c) => c.muted), isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState — performOnActiveCall
  // ---------------------------------------------------------------------------

  group('CallState.performOnActiveCall', () {
    test('returns null when callId is not found', () {
      const state = CallState();
      final result = state.performOnActiveCall<String>('missing', (c) => c.callId);
      expect(result, isNull);
    });

    test('invokes the callback with the matching call and returns its result', () {
      final call = _makeCall(callId: 'c1', displayName: 'Alice');
      final state = CallState(activeCalls: [call]);
      final result = state.performOnActiveCall<String>('c1', (c) => c.displayName!);
      expect(result, 'Alice');
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: incoming call full lifecycle
  // ---------------------------------------------------------------------------

  group('Scenario: incoming call lifecycle', () {
    test('push notification creates a call in incomingFromPush status', () {
      final call = _makeCall(
        direction: CallDirection.incoming,
        processingStatus: CallProcessingStatus.incomingFromPush,
      );
      final state = CallState(activeCalls: [call]);

      expect(state.isActive, isTrue);
      expect(state.activeCalls.first.processingStatus, CallProcessingStatus.incomingFromPush);
      expect(state.activeCalls.first.wasAccepted, isFalse);
    });

    test('signaling offer updates call to incomingFromOffer', () {
      final call = _makeCall(
        direction: CallDirection.incoming,
        processingStatus: CallProcessingStatus.incomingFromOffer,
      );
      final state = CallState(activeCalls: [call]);
      expect(state.activeCalls.first.processingStatus, CallProcessingStatus.incomingFromOffer);
    });

    test('user answers — call moves through answer phases to connected', () {
      const phases = [
        CallProcessingStatus.incomingSubmittedAnswer,
        CallProcessingStatus.incomingPerformingStarted,
        CallProcessingStatus.incomingInitializingMedia,
        CallProcessingStatus.incomingAnswering,
        CallProcessingStatus.connected,
      ];
      for (final phase in phases) {
        final call = _makeCall(processingStatus: phase);
        final state = CallState(activeCalls: [call]);
        expect(state.activeCalls.first.processingStatus, phase);
      }
    });

    test('connected incoming call has acceptedTime set', () {
      final call = _makeCall(processingStatus: CallProcessingStatus.connected, acceptedTime: DateTime(2024));
      expect(call.wasAccepted, isTrue);
    });

    test('call removed after hangup', () {
      final call = _makeCall(callId: 'inc-1');
      final state = CallState(activeCalls: [call]);
      final after = state.copyWithPopActiveCall('inc-1');
      expect(after.isActive, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: outgoing call full lifecycle
  // ---------------------------------------------------------------------------

  group('Scenario: outgoing call lifecycle', () {
    test('outgoing call starts in outgoingCreated', () {
      final call = _makeCall(
        callId: 'out-1',
        direction: CallDirection.outgoing,
        processingStatus: CallProcessingStatus.outgoingCreated,
      );
      final state = CallState(activeCalls: [call]);
      expect(state.isActive, isTrue);
      expect(state.activeCalls.first.processingStatus, CallProcessingStatus.outgoingCreated);
    });

    test('ringing phase is reached after offer is sent', () {
      final call = _makeCall(direction: CallDirection.outgoing, processingStatus: CallProcessingStatus.outgoingRinging);
      expect(call.processingStatus, CallProcessingStatus.outgoingRinging);
    });

    test('call reaches connected when remote accepts', () {
      final call = _makeCall(
        direction: CallDirection.outgoing,
        processingStatus: CallProcessingStatus.connected,
        acceptedTime: DateTime(2024),
      );
      expect(call.processingStatus, CallProcessingStatus.connected);
      expect(call.wasAccepted, isTrue);
    });

    test('outgoing call removed from state after hangup', () {
      final call = _makeCall(callId: 'out-1', direction: CallDirection.outgoing);
      final state = CallState(activeCalls: [call]);
      final after = state.copyWithPopActiveCall('out-1');
      expect(after.isActive, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: declined / unanswered call
  // ---------------------------------------------------------------------------

  group('Scenario: declined / unanswered call', () {
    test('unanswered call has no acceptedTime but has hungUpTime', () {
      final call = _makeCall(
        processingStatus: CallProcessingStatus.disconnecting,
        acceptedTime: null,
        hungUpTime: DateTime(2024),
      );
      expect(call.wasAccepted, isFalse);
      expect(call.wasHungUp, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: call on hold
  // ---------------------------------------------------------------------------

  group('Scenario: call hold / unhold', () {
    test('hold sets held flag on the call', () {
      final call = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [call]);
      final afterHold = state.copyWithMappedActiveCall('c1', (c) => c.copyWith(held: true));

      expect(afterHold.activeCalls.first.held, isTrue);
    });

    test('unhold clears held flag', () {
      final call = _makeCall(callId: 'c1', held: true);
      final state = CallState(activeCalls: [call]);
      final afterUnhold = state.copyWithMappedActiveCall('c1', (c) => c.copyWith(held: false));

      expect(afterUnhold.activeCalls.first.held, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: mute / unmute
  // ---------------------------------------------------------------------------

  group('Scenario: mute / unmute', () {
    test('mute sets the muted flag', () {
      final call = _makeCall(callId: 'c1', muted: false);
      final state = CallState(activeCalls: [call]);
      final muted = state.copyWithMappedActiveCall('c1', (c) => c.copyWith(muted: true));
      expect(muted.activeCalls.first.muted, isTrue);
    });

    test('unmute clears the muted flag', () {
      final call = _makeCall(callId: 'c1', muted: true);
      final state = CallState(activeCalls: [call]);
      final unmuted = state.copyWithMappedActiveCall('c1', (c) => c.copyWith(muted: false));
      expect(unmuted.activeCalls.first.muted, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: two simultaneous calls (one held, one active)
  // ---------------------------------------------------------------------------

  group('Scenario: two simultaneous calls', () {
    test('current returns the non-held call', () {
      final held = _makeCall(callId: 'held', held: true);
      final active = _makeCall(callId: 'active', held: false);
      final state = CallState(activeCalls: [held, active]);

      expect(state.activeCalls.current.callId, 'active');
      expect(state.activeCalls.nonCurrent.single.callId, 'held');
    });

    test('both calls are reflected in the state', () {
      final c1 = _makeCall(callId: 'c1');
      final c2 = _makeCall(callId: 'c2');
      final state = CallState(activeCalls: [c1, c2]);
      expect(state.activeCalls.length, 2);
      expect(state.isActive, isTrue);
    });

    test('removing one call leaves the other active', () {
      final c1 = _makeCall(callId: 'c1');
      final c2 = _makeCall(callId: 'c2');
      final state = CallState(activeCalls: [c1, c2]);
      final next = state.copyWithPopActiveCall('c1');

      expect(next.activeCalls.length, 1);
      expect(next.activeCalls.first.callId, 'c2');
      expect(next.isActive, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: blind transfer flow in state
  // ---------------------------------------------------------------------------

  group('Scenario: blind transfer flow', () {
    test('step 1 — BlindTransferInitiated marks intent', () {
      final call = _makeCall(callId: 'c1', transfer: const Transfer.blindTransferInitiated());
      final state = CallState(activeCalls: [call]);
      expect(state.isBlingTransferInitiated, isTrue);
      expect(state.activeCalls.blindTransferInitiated?.callId, 'c1');
    });

    test('step 2 — BlindTransferTransferSubmitted records target number', () {
      final call = _makeCall(
        callId: 'c1',
        transfer: const Transfer.blindTransferTransferSubmitted(toNumber: '+1234567890'),
      );
      final state = CallState(activeCalls: [call]);
      expect(state.isBlingTransferInitiated, isFalse);
      final t = state.activeCalls.first.transfer as BlindTransferTransferSubmitted;
      expect(t.toNumber, '+1234567890');
    });

    test('step 3 — Transfering (blind) shows transfer in progress', () {
      final call = _makeCall(
        callId: 'c1',
        transfer: const Transfer.transfering(fromAttendedTransfer: false, fromBlindTransfer: true),
      );
      final state = CallState(activeCalls: [call]);
      final t = state.activeCalls.first.transfer as Transfering;
      expect(t.fromBlindTransfer, isTrue);
      expect(t.fromAttendedTransfer, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: attended transfer flow in state
  // ---------------------------------------------------------------------------

  group('Scenario: attended transfer flow', () {
    test('AttendedTransferTransferSubmitted contains replaceCallId', () {
      final call = _makeCall(
        callId: 'c1',
        transfer: const Transfer.attendedTransferTransferSubmitted(replaceCallId: 'replace-1'),
      );
      final t = call.transfer as AttendedTransferTransferSubmitted;
      expect(t.replaceCallId, 'replace-1');
    });

    test('AttendedTransferConfirmationRequested prompts user for decision', () {
      final call = _makeCall(
        callId: 'c1',
        transfer: const Transfer.attendedTransferConfirmationRequested(
          referId: 'ref-1',
          referTo: '+380991111111',
          referredBy: '+380992222222',
        ),
      );
      expect(call.transfer, isA<AttendedTransferConfirmationRequested>());
    });

    test('InviteToAttendedTransfer represents an incoming transfer invitation', () {
      final call = _makeCall(
        callId: 'c2',
        transfer: const Transfer.inviteToAttendedTransfer(replaceCallId: 'c1', referredBy: 'transferor'),
      );
      final t = call.transfer as InviteToAttendedTransfer;
      expect(t.replaceCallId, 'c1');
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: video call — camera toggle
  // ---------------------------------------------------------------------------

  group('Scenario: video call camera toggle', () {
    test('video flag false means audio-only call', () {
      final call = _makeCall(video: false);
      expect(call.isCameraActive, isFalse);
    });

    test('video flag true but no stream — camera not yet active', () {
      final call = _makeCall(video: true);
      // localStream is null -> hasLocalVideoTrack == false -> isCameraActive == false
      expect(call.hasLocalVideoTrack, isFalse);
      expect(call.isCameraActive, isFalse);
    });

    test('toggling video flag from false to true via copyWith', () {
      final call = _makeCall(video: false);
      final upgraded = call.copyWith(video: true);
      expect(upgraded.video, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: audio device state
  // ---------------------------------------------------------------------------

  group('CallState audio devices', () {
    test('audioDevice is null by default', () {
      const state = CallState();
      expect(state.audioDevice, isNull);
    });

    test('earpiece device is reflected in state', () {
      final earpiece = CallAudioDevice(type: CallAudioDeviceType.earpiece);
      final state = CallState(audioDevice: earpiece);
      expect(state.audioDevice?.type, CallAudioDeviceType.earpiece);
    });

    test('speaker device is reflected in state', () {
      final speaker = CallAudioDevice(type: CallAudioDeviceType.speaker);
      final state = CallState(audioDevice: speaker);
      expect(state.audioDevice?.type, CallAudioDeviceType.speaker);
    });

    test('availableAudioDevices onlyBuiltIn when only earpiece and speaker present', () {
      final List<CallAudioDevice> devices = [
        CallAudioDevice(type: CallAudioDeviceType.earpiece),
        CallAudioDevice(type: CallAudioDeviceType.speaker),
      ];
      expect(devices.onlyBuiltIn, isTrue);
    });

    test('availableAudioDevices onlyBuiltIn is false when bluetooth present', () {
      final List<CallAudioDevice> devices = [
        CallAudioDevice(type: CallAudioDeviceType.earpiece),
        CallAudioDevice(type: CallAudioDeviceType.bluetooth),
      ];
      expect(devices.onlyBuiltIn, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: app lifecycle changes — minimized state
  // ---------------------------------------------------------------------------

  group('CallState minimized / display transitions', () {
    test('minimized null + no calls = display none', () {
      const state = CallState(minimized: null);
      expect(state.display, CallDisplay.none);
    });

    test('screen opened (minimized = false) + no calls = noneScreen', () {
      const state = CallState(minimized: false);
      expect(state.display, CallDisplay.noneScreen);
    });

    test('call arrives while screen is open = display screen', () {
      final state = CallState(activeCalls: [_makeCall()], minimized: null);
      expect(state.display, CallDisplay.screen);
    });

    test('user minimizes active call = display overlay', () {
      final state = CallState(activeCalls: [_makeCall()], minimized: true);
      expect(state.display, CallDisplay.overlay);
    });

    test('last call ends while minimized — minimized resets to null', () {
      final call = _makeCall(callId: 'c1');
      final state = CallState(activeCalls: [call], minimized: true);
      final after = state.copyWithPopActiveCall('c1');
      expect(after.activeCalls, isEmpty);
      expect(after.minimized, isNull);
      expect(after.display, CallDisplay.none);
    });
  });

  // ---------------------------------------------------------------------------
  // CallServiceState — status derivation
  // ---------------------------------------------------------------------------

  group('CallServiceState.status', () {
    test('connectivityNone when network is unavailable', () {
      const s = CallServiceState(networkStatus: NetworkStatus.none);
      expect(s.status, CallStatus.connectivityNone);
    });

    test('connectError when last connect attempt failed', () {
      const s = CallServiceState(lastSignalingClientConnectError: 'timeout');
      expect(s.status, CallStatus.connectError);
    });

    test('inProgress when still connecting without errors', () {
      const s = CallServiceState(signalingClientStatus: SignalingClientStatus.connecting);
      expect(s.status, CallStatus.inProgress);
    });

    test('default CallServiceState results in inProgress status', () {
      const s = CallServiceState();
      expect(s.status, CallStatus.inProgress);
    });
  });

  // ---------------------------------------------------------------------------
  // Transfer — blind transfer Transfering state detection
  //
  // Mirrors the pattern-match logic in CallBloc.__onCallPerformEventEnded that
  // decides whether to skip the hangup request when a blind transfer is in the
  // Transfering state (server started to process it).
  // ---------------------------------------------------------------------------

  group('Transfer — isBlindTransferInTransferingState detection', () {
    // Replicates the exact switch used in __onCallPerformEventEnded.
    bool isBlindTransferInTransferingState(Transfer? transfer) {
      return switch (transfer) {
        Transfering(:final fromBlindTransfer) => fromBlindTransfer,
        _ => false,
      };
    }

    test('Transfering(fromBlindTransfer: true) is detected as blind transfer in Transfering state', () {
      const transfer = Transfer.transfering(fromBlindTransfer: true, fromAttendedTransfer: false);
      expect(isBlindTransferInTransferingState(transfer), isTrue);
    });

    test('Transfering(fromBlindTransfer: false) is not detected as blind transfer in Transfering state', () {
      const transfer = Transfer.transfering(fromBlindTransfer: false, fromAttendedTransfer: true);
      expect(isBlindTransferInTransferingState(transfer), isFalse);
    });

    test('BlindTransferTransferSubmitted is not yet in Transfering state', () {
      const transfer = Transfer.blindTransferTransferSubmitted(toNumber: '+1234567890');
      expect(isBlindTransferInTransferingState(transfer), isFalse);
    });

    test('BlindTransferInitiated is not in Transfering state', () {
      const transfer = Transfer.blindTransferInitiated();
      expect(isBlindTransferInTransferingState(transfer), isFalse);
    });

    test('null (no transfer in progress) is not in Transfering state', () {
      expect(isBlindTransferInTransferingState(null), isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // JsepValue — SDP media detection
  // ---------------------------------------------------------------------------

  group('JsepValue SDP parsing', () {
    const audioSdp = 'm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n';
    const videoSdp = 'm=video 9 UDP/TLS/RTP/SAVPF 96\r\n';
    const disabledAudioSdp = 'm=audio 0 RTP/AVP 0\r\n';

    JsepValue makeJsep(String? sdp) => JsepValue({'type': 'offer', 'sdp': sdp});

    test('hasAudio returns true when SDP contains active audio section', () {
      expect(makeJsep(audioSdp).hasAudio, isTrue);
    });

    test('hasAudio returns false when audio section is disabled (port 0)', () {
      expect(makeJsep(disabledAudioSdp).hasAudio, isFalse);
    });

    test('hasVideo returns true when SDP contains video section', () {
      expect(makeJsep(videoSdp).hasVideo, isTrue);
    });

    test('hasVideo returns false when no video section', () {
      expect(makeJsep(audioSdp).hasVideo, isFalse);
    });

    test('hasAudio and hasVideo both true for combined SDP', () {
      final jsep = makeJsep('$audioSdp$videoSdp');
      expect(jsep.hasAudio, isTrue);
      expect(jsep.hasVideo, isTrue);
    });

    test('hasAudio and hasVideo false when SDP is null', () {
      expect(makeJsep(null).hasAudio, isFalse);
      expect(makeJsep(null).hasVideo, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // CallState.toLinesState
  // ---------------------------------------------------------------------------

  const kRegistered = CallServiceState(registration: Registration(status: RegistrationStatus.registered));

  group('CallState.toLinesState — pre-handshake', () {
    test('returns blank when linesCount is 0 and handshake not established', () {
      final state = CallState(linesCount: 0);
      expect(state.isHandshakeEstablished, isFalse);
      expect(state.toLinesState(), LinesState.blank());
      expect(state.toLinesState().isBlank, isTrue);
    });

    test('returns blank regardless of activeCalls before handshake', () {
      final state = CallState(linesCount: 0, activeCalls: [_makeCall(line: null)]);
      expect(state.toLinesState(), LinesState.blank());
    });
  });

  group('CallState.toLinesState — post-handshake with 0 main lines', () {
    test('returns non-blank with idle guest line when no calls', () {
      final state = CallState(linesCount: 0, callServiceState: kRegistered);
      final result = state.toLinesState();
      expect(result.isBlank, isFalse);
      expect(result.mainLines, isEmpty);
      expect(result.guestLine, LineState.idle());
    });

    test('returns guest line inUse when guest call is active (line == null)', () {
      final state = CallState(linesCount: 0, callServiceState: kRegistered, activeCalls: [_makeCall(line: null)]);
      final result = state.toLinesState();
      expect(result.mainLines, isEmpty);
      expect(result.guestLine, LineState.inUse(callId: 'call-1', ringingOnly: false));
    });
  });

  group('ActiveCall.isRingingOnly', () {
    test('an incoming call that rings, from a push or an offer, has only rung', () {
      expect(_makeCall(processingStatus: CallProcessingStatus.incomingFromPush).isRingingOnly, isTrue);
      expect(_makeCall(processingStatus: CallProcessingStatus.incomingFromOffer).isRingingOnly, isTrue);
    });

    test('an incoming call ending with no answer started has only rung', () {
      expect(_makeCall(processingStatus: CallProcessingStatus.disconnecting).isRingingOnly, isTrue);
    });

    test('an answer started here makes the call more than ringing, before the accept', () {
      for (final status in [
        CallProcessingStatus.incomingSubmittedAnswer,
        CallProcessingStatus.incomingPerformingStarted,
        CallProcessingStatus.incomingInitializingMedia,
        CallProcessingStatus.incomingRestoringMedia,
        CallProcessingStatus.incomingAnswering,
        CallProcessingStatus.connected,
      ]) {
        expect(_makeCall(processingStatus: status).isRingingOnly, isFalse, reason: '$status');
      }
    });

    test('an accepted or an outgoing call is not ringing only', () {
      expect(
        _makeCall(processingStatus: CallProcessingStatus.disconnecting, acceptedTime: DateTime(2026)).isRingingOnly,
        isFalse,
      );
      expect(
        _makeCall(
          direction: CallDirection.outgoing,
          processingStatus: CallProcessingStatus.disconnecting,
        ).isRingingOnly,
        isFalse,
      );
    });
  });

  group('CallState.toLinesState — post-handshake with main lines', () {
    test('all lines idle when no active calls', () {
      final state = CallState(linesCount: 2, callServiceState: kRegistered);
      final result = state.toLinesState();
      expect(result.mainLines, [LineState.idle(), LineState.idle()]);
      expect(result.guestLine, LineState.idle());
    });

    test('line 0 inUse when call on line 0', () {
      final state = CallState(
        linesCount: 2,
        callServiceState: kRegistered,
        activeCalls: [_makeCall(callId: 'c1', line: 0)],
      );
      final result = state.toLinesState();
      expect(result.mainLines[0], LineState.inUse(callId: 'c1', ringingOnly: false));
      expect(result.mainLines[1], LineState.idle());
    });

    test('line 1 inUse when call on line 1', () {
      final state = CallState(
        linesCount: 2,
        callServiceState: kRegistered,
        activeCalls: [_makeCall(callId: 'c1', line: 1)],
      );
      final result = state.toLinesState();
      expect(result.mainLines[0], LineState.idle());
      expect(result.mainLines[1], LineState.inUse(callId: 'c1', ringingOnly: false));
    });

    test('all lines inUse when calls on every line', () {
      final state = CallState(
        linesCount: 2,
        callServiceState: kRegistered,
        activeCalls: [
          _makeCall(callId: 'c1', line: 0),
          _makeCall(callId: 'c2', line: 1),
        ],
      );
      final result = state.toLinesState();
      expect(result.mainLines, [
        LineState.inUse(callId: 'c1', ringingOnly: false),
        LineState.inUse(callId: 'c2', ringingOnly: false),
      ]);
    });

    test('guest line inUse when guest call present alongside main calls', () {
      final state = CallState(
        linesCount: 2,
        callServiceState: kRegistered,
        activeCalls: [
          _makeCall(callId: 'c1', line: 0),
          _makeCall(callId: 'c2', line: null),
        ],
      );
      final result = state.toLinesState();
      expect(result.mainLines[0], LineState.inUse(callId: 'c1', ringingOnly: false));
      expect(result.mainLines[1], LineState.idle());
      expect(result.guestLine, LineState.inUse(callId: 'c2', ringingOnly: false));
    });

    test('line marks an incoming call with no answer started here as ringing only', () {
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

    test('guest line idle when no guest call', () {
      final state = CallState(
        linesCount: 1,
        callServiceState: kRegistered,
        activeCalls: [_makeCall(callId: 'c1', line: 0)],
      );
      expect(state.toLinesState().guestLine, LineState.idle());
    });
  });

  // ---------------------------------------------------------------------------
  // Scenario: push → signaling line handoff (WT-1091)
  //
  // When an incoming call arrives via FCM push, CallBloc registers it with
  // line -1 (kUndefinedLine) as a placeholder. When the signaling WebSocket
  // later delivers the same call ID with a real line, the "call to myself"
  // guard must NOT fire — it should only fire when an already-lined call gets
  // a different real line (genuine call-to-myself or transfer-to-myself case).
  // ---------------------------------------------------------------------------

  group('Scenario: push → signaling line handoff (WT-1091)', () {
    const kUndefinedLine = -1;

    test('push-registered call has undefined line (-1)', () {
      final call = _makeCall(
        callId: 'push-call',
        line: kUndefinedLine,
        processingStatus: CallProcessingStatus.incomingFromPush,
      );
      expect(call.line, kUndefinedLine);
    });

    test('line-mismatch guard does NOT fire for push placeholder vs real line', () {
      // Simulates the condition in __onCallSignalingEventIncoming after the fix.
      // Push-registered call has line -1; signaling delivers line 0.
      final pushCall = _makeCall(callId: 'c1', line: kUndefinedLine);
      const signalingLine = 0;

      // Fixed condition: exclude kUndefinedLine from the mismatch check.
      final shouldDecline = pushCall.line != kUndefinedLine && pushCall.line != signalingLine;
      expect(shouldDecline, isFalse);
    });

    test('line-mismatch guard DOES fire when both lines are real and different', () {
      // Call already has a real line (0); signaling brings a new real line (1)
      // → this is the genuine "call to myself" scenario.
      final existingCall = _makeCall(callId: 'c1', line: 0);
      const signalingLine = 1;

      final shouldDecline = existingCall.line != kUndefinedLine && existingCall.line != signalingLine;
      expect(shouldDecline, isTrue);
    });

    test('line-mismatch guard does not fire when lines match', () {
      final existingCall = _makeCall(callId: 'c1', line: 0);
      const signalingLine = 0;

      final shouldDecline = existingCall.line != kUndefinedLine && existingCall.line != signalingLine;
      expect(shouldDecline, isFalse);
    });

    test('copyWith updates push-placeholder line to real line from signaling', () {
      final pushCall = _makeCall(
        callId: 'c1',
        line: kUndefinedLine,
        processingStatus: CallProcessingStatus.incomingFromPush,
      );
      final state = CallState(activeCalls: [pushCall]);

      // Signaling arrives with real line 0 — CallBloc calls copyWith.
      final updated = state.copyWithMappedActiveCall(
        'c1',
        (c) => c.copyWith(line: 0, processingStatus: CallProcessingStatus.incomingFromOffer),
      );

      final call = updated.activeCalls.first;
      expect(call.line, 0);
      expect(call.processingStatus, CallProcessingStatus.incomingFromOffer);
    });
  });
  // ---------------------------------------------------------------------------
  // CallState.callsToTerminate — handshake reconciliation (WT-1083)
  // ---------------------------------------------------------------------------

  group('CallState.callsToTerminate', () {
    test('terminates call absent from handshake lines', () {
      final call = _makeCall(callId: 'c1', processingStatus: CallProcessingStatus.connected);
      final state = CallState(activeCalls: [call]);
      expect(state.callsToTerminate({}), [call]);
    });

    test('keeps call that is present in handshake lines', () {
      final call = _makeCall(callId: 'c1', processingStatus: CallProcessingStatus.connected);
      final state = CallState(activeCalls: [call]);
      expect(state.callsToTerminate({'c1'}), isEmpty);
    });

    test('keeps outgoing call with isPreOfferSent status absent from handshake', () {
      for (final status in [
        CallProcessingStatus.outgoingCreated,
        CallProcessingStatus.outgoingCreatedFromRefer,
        CallProcessingStatus.outgoingConnectingToSignaling,
        CallProcessingStatus.outgoingInitializingMedia,
        CallProcessingStatus.outgoingOfferPreparing,
      ]) {
        final call = _makeCall(callId: 'c1', direction: CallDirection.outgoing, processingStatus: status);
        final state = CallState(activeCalls: [call]);
        expect(state.callsToTerminate({}), isEmpty, reason: 'should skip $status');
      }
    });

    test('terminates outgoing call at outgoingOfferSent absent from handshake', () {
      final call = _makeCall(
        callId: 'c1',
        direction: CallDirection.outgoing,
        processingStatus: CallProcessingStatus.outgoingOfferSent,
      );
      final state = CallState(activeCalls: [call]);
      expect(state.callsToTerminate({}), [call]);
    });

    test('terminates outgoing call at outgoingRinging absent from handshake', () {
      final call = _makeCall(
        callId: 'c1',
        direction: CallDirection.outgoing,
        processingStatus: CallProcessingStatus.outgoingRinging,
      );
      final state = CallState(activeCalls: [call]);
      expect(state.callsToTerminate({}), [call]);
    });

    test('keeps outgoing isPreOfferSent call even if other calls are terminated', () {
      final inFlight = _makeCall(
        callId: 'in-flight',
        direction: CallDirection.outgoing,
        processingStatus: CallProcessingStatus.outgoingOfferPreparing,
      );
      final dead = _makeCall(callId: 'dead', processingStatus: CallProcessingStatus.connected);
      final state = CallState(activeCalls: [inFlight, dead]);
      expect(state.callsToTerminate({}), [dead]);
    });

    test('returns empty when all calls are in handshake lines', () {
      final calls = [_makeCall(callId: 'c1'), _makeCall(callId: 'c2')];
      final state = CallState(activeCalls: calls);
      expect(state.callsToTerminate({'c1', 'c2'}), isEmpty);
    });
  });

  // ---------------------------------------------------------------------------
  // ActiveCall - local ringback vs early media
  // ---------------------------------------------------------------------------

  group('ActiveCall.shouldPlayLocalRingback', () {
    test('plays by default - nothing is coming from the network yet', () {
      expect(_makeCall(direction: CallDirection.outgoing).earlyMedia, isFalse);
      expect(_makeCall(direction: CallDirection.outgoing).shouldPlayLocalRingback, isTrue);
    });

    test('an incoming call never wants it - it has its own ringtone', () {
      expect(_makeCall(direction: CallDirection.incoming).shouldPlayLocalRingback, isFalse);
    });

    test('stays off once the network sends its own audio', () {
      final call = _makeCall(direction: CallDirection.outgoing).copyWith(earlyMedia: true);
      expect(call.shouldPlayLocalRingback, isFalse);
    });

    test('a ringing answer after the network audio does not bring it back', () {
      final call = _makeCall(
        direction: CallDirection.outgoing,
        processingStatus: CallProcessingStatus.outgoingOfferSent,
      ).copyWith(earlyMedia: true).copyWith(processingStatus: CallProcessingStatus.outgoingRinging);
      expect(call.shouldPlayLocalRingback, isFalse);
    });

    test('an answered or ended call does not want the tone', () {
      final answered = _makeCall(direction: CallDirection.outgoing, acceptedTime: DateTime(2024));
      expect(answered.shouldPlayLocalRingback, isFalse);

      final ended = _makeCall(direction: CallDirection.outgoing, hungUpTime: DateTime(2024));
      expect(ended.shouldPlayLocalRingback, isFalse);
    });

    test('other calls are unaffected - the flag is per call', () {
      final withEarlyMedia = _makeCall(callId: 'c1', direction: CallDirection.outgoing).copyWith(earlyMedia: true);
      final plain = _makeCall(callId: 'c2', direction: CallDirection.outgoing);
      expect(withEarlyMedia.shouldPlayLocalRingback, isFalse);
      expect(plain.shouldPlayLocalRingback, isTrue);
    });
  });
  // ---------------------------------------------------------------------------
  // CallState — calling somebody into the conversation
  // ---------------------------------------------------------------------------

  group('CallState.addParticipantAvailability', () {
    final answered = DateTime(2024);

    AddParticipantAvailability ofCall(CallState state, {bool enabled = true, String? anchorCallId = 'b'}) =>
        state.addParticipantAvailability(isConferenceEnabled: enabled, anchorCallId: anchorCallId);

    test('is hidden where the server cannot build a room', () {
      final state = CallState(
        linesCount: 2,
        activeCalls: [_makeCall(callId: 'b', acceptedTime: answered)],
      );
      expect(ofCall(state, enabled: false), AddParticipantAvailability.hidden);
    });

    test('is available for an answered audio call with a free line', () {
      final state = CallState(
        linesCount: 2,
        activeCalls: [_makeCall(callId: 'b', acceptedTime: answered)],
      );
      expect(ofCall(state), AddParticipantAvailability.available);
    });

    test('is unavailable with no call to bring anybody into', () {
      final state = CallState(
        linesCount: 2,
        activeCalls: [_makeCall(callId: 'b', acceptedTime: answered)],
      );
      expect(ofCall(state, anchorCallId: null), AddParticipantAvailability.unavailable);
    });

    test('says so when every main line is taken', () {
      final state = CallState(
        linesCount: 2,
        activeCalls: [
          _makeCall(callId: 'b', acceptedTime: answered),
          _makeCall(callId: 'd', line: 1, acceptedTime: answered, held: true),
        ],
      );
      expect(ofCall(state), AddParticipantAvailability.noFreeLine);
    });

    test('a guest-line call does not take a main line', () {
      final state = CallState(
        linesCount: 2,
        activeCalls: [
          _makeCall(callId: 'b', acceptedTime: answered),
          _makeCall(callId: 'g', line: null, acceptedTime: answered),
        ],
      );
      expect(ofCall(state), AddParticipantAvailability.available);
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

    test('is unavailable while another linked call is under way', () {
      final state = CallState(
        linesCount: 3,
        activeCalls: [_makeCall(callId: 'b', acceptedTime: answered)],
        linkedCall: const LinkedCall(callId: 'c', anchorCallId: 'b', purpose: LinkedCallPurpose.attendedTransfer),
      );
      expect(ofCall(state), AddParticipantAvailability.unavailable);
    });

    test('a leg brings somebody into the room; a call next to the room does not', () {
      final state = CallState(
        linesCount: 4,
        activeCalls: [
          _makeCall(callId: 'a', acceptedTime: answered),
          _makeCall(callId: 'b', line: 1, acceptedTime: answered),
          _makeCall(callId: 'd', line: 2, acceptedTime: answered),
        ],
        conference: const ConferenceState(phase: ConferencePhase.active, legs: {'a': 0, 'b': 1}),
      );
      expect(ofCall(state, anchorCallId: 'a'), AddParticipantAvailability.available);
      expect(ofCall(state, anchorCallId: 'd'), AddParticipantAvailability.unavailable);
    });

    test('a room still assembling cannot take anybody yet', () {
      final state = CallState(
        linesCount: 3,
        activeCalls: [
          _makeCall(callId: 'a', acceptedTime: answered),
          _makeCall(callId: 'b', line: 1, acceptedTime: answered),
        ],
        conference: const ConferenceState(phase: ConferencePhase.assembling, legs: {'a': 0, 'b': 1}),
      );
      expect(ofCall(state, anchorCallId: 'a'), AddParticipantAvailability.unavailable);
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

  group('LinkedCall.answeredTransferCallIn', () {
    test('names no call for one placed to join: only a consultation is handed over', () {
      final calls = [_makeCall(callId: 'c', line: 1, acceptedTime: DateTime(2024))];
      expect(
        const LinkedCall(callId: 'c', anchorCallId: 'b', purpose: LinkedCallPurpose.join).answeredTransferCallIn(calls),
        isNull,
      );
      expect(
        const LinkedCall(
          callId: 'c',
          anchorCallId: 'b',
          purpose: LinkedCallPurpose.attendedTransfer,
        ).answeredTransferCallIn(calls)?.callId,
        'c',
      );
    });
  });
  group('CallState.handOverFor', () {
    final held = _makeCall(callId: 'b', line: 0, held: true, acceptedTime: DateTime(2024));
    final live = _makeCall(callId: 'c', line: 1, acceptedTime: DateTime(2024));

    // Each entry as `listed: referor -> replace`, the calls by id.
    List<String>? entries(CallState state, String focused) => state
        .handOverFor(focused)
        ?.entries
        .map((e) => '${e.listedCall.callId}: ${e.referorCall.callId} -> ${e.replaceCall.callId}')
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
