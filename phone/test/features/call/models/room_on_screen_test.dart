import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../view/call_active_scaffold_harness.dart';

/// The room the call screen is about: whether it may be in full screen, has a
/// picture, and which room it is - one answer for the control and the pages.
void main() {
  final anna = makeCall(callId: 'anna', acceptedTime: DateTime(2024));
  final outside = makeCall(callId: 'outside', acceptedTime: DateTime(2024)).copyWith(line: 2);
  final ringing = makeCall(callId: 'ringing', processingStatus: CallProcessingStatus.incomingFromOffer);
  final voices = ConferenceState(phase: ConferencePhase.active, room: 7, legs: const {'anna': 0, 'boris': 1});
  final cameras = voices.copyWith(
    videoFeeds: {2: ParticipantCamera(stream: _Camera(), trackId: 'boris-video')},
  );

  RoomOnScreen hosted(ConferenceState conference, {ActiveCall? focused, ScreenShareStatus? share}) =>
      RoomOnScreen.of(conference: conference, focusedCall: focused ?? anna, invitedVideo: null, share: share);

  group('a room of this client', () {
    test('a room of voices applies but offers no full screen', () {
      final room = hosted(voices);
      expect(room.applies, isTrue);
      expect(room.hasPicture, isFalse);
      expect(room.offersFullScreen, isFalse);
    });

    test('a camera or a screen shared to the room is a picture', () {
      expect(hosted(cameras).offersFullScreen, isTrue);
      expect(hosted(voices, share: ScreenShareStatus.starting).offersFullScreen, isTrue);
    });

    test('a call outside the room or a ringing one keeps the picture but does not apply', () {
      for (final focused in [outside, ringing]) {
        final room = hosted(cameras, focused: focused);
        expect(room.applies, isFalse, reason: focused.callId);
        expect(room.hasPicture, isTrue, reason: focused.callId);
        expect(room.offersFullScreen, isFalse, reason: focused.callId);
      }
    });

    test('is named by the room the server gave it, and lists its legs', () {
      expect(hosted(voices).key, hosted(cameras, focused: outside).key);
      expect(hosted(voices).key, isNot(hosted(voices.copyWith(room: 8)).key));
      expect(hosted(voices).lists('boris'), isTrue);
      expect(hosted(voices).lists('outside'), isFalse);
    });
  });

  group('a room somebody else holds', () {
    final host = makeCall(callId: 'host', acceptedTime: DateTime(2024)).copyWith(line: 1);
    const listed = InvitedConferenceVideo(
      line: 1,
      participants: [InvitedParticipant(feed: 1, host: true), InvitedParticipant(feed: 3)],
    );
    final withCamera = InvitedConferenceVideo(
      line: 1,
      participants: listed.participants,
      feeds: {3: ParticipantCamera(stream: _Camera(), trackId: 'feed-3-video')},
    );

    RoomOnScreen invited(InvitedConferenceVideo? video, {ActiveCall? focused}) => RoomOnScreen.of(
      conference: const ConferenceState(),
      focusedCall: focused ?? host,
      invitedVideo: video,
      share: null,
    );

    test('applies through the call it takes part by, answered and not held', () {
      expect(invited(withCamera).offersFullScreen, isTrue);
      expect(invited(listed).offersFullScreen, isFalse, reason: 'no picture');
      expect(invited(withCamera, focused: host.copyWith(held: true)).applies, isFalse);
      expect(invited(withCamera, focused: outside).applies, isFalse);
      expect(invited(withCamera, focused: outside).hasPicture, isTrue, reason: 'the room has it while away');
    });

    test('is named by its line, lists its participants by feed, and is nothing without a room', () {
      expect(invited(listed).key, invited(withCamera, focused: outside).key);
      expect(invited(listed).lists(InvitedConferenceVideo.idOf(3)), isTrue);
      expect(invited(listed).lists(InvitedConferenceVideo.idOf(4)), isFalse);
      final none = invited(null);
      expect(none.key, isNull);
      expect(none.applies, isFalse);
      expect(none.hasPicture, isFalse);
    });
  });
}

class _Camera extends Fake implements MediaStream {}
