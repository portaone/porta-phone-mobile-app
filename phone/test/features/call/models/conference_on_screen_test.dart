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

  ConferenceOnScreen hosted(ConferenceState conference, {ActiveCall? focused, ScreenShareStatus? share}) =>
      ConferenceOnScreen.of(conference: conference, focusedCall: focused ?? anna, invitedVideo: null, share: share);

  group('a room of this client', () {
    test('a room of voices fullScreenAllowed but offers no full screen', () {
      final room = hosted(voices);
      expect(room.fullScreenAllowed, isTrue);
      expect(room.hasVideo, isFalse);
      expect(room.offersFullScreen, isFalse);
    });

    test('a camera or a screen shared to the room is a picture', () {
      expect(hosted(cameras).offersFullScreen, isTrue);
      expect(hosted(voices, share: ScreenShareStatus.starting).offersFullScreen, isTrue);
    });

    test('video this phone cannot decode offers the full screen: only its tiles say why there is no picture', () {
      expect(hosted(voices.copyWith(undecodableVideo: const {2})).offersFullScreen, isTrue);
      final invitedRoom = InvitedConferenceVideo(line: 0, undecodable: const {1});
      expect(invitedRoom.hasVideo, isTrue);
    });

    test('a call outside the room or a ringing one keeps the picture but does not apply', () {
      for (final focused in [outside, ringing]) {
        final room = hosted(cameras, focused: focused);
        expect(room.fullScreenAllowed, isFalse, reason: focused.callId);
        expect(room.hasVideo, isTrue, reason: focused.callId);
        expect(room.offersFullScreen, isFalse, reason: focused.callId);
      }
    });

    test('is named by the room the server gave it, and lists its legs', () {
      expect(hosted(voices).identity, hosted(cameras, focused: outside).identity);
      expect(hosted(voices).identity, isNot(hosted(voices.copyWith(room: 8)).identity));
      expect(hosted(voices).hasParticipant('boris'), isTrue);
      expect(hosted(voices).hasParticipant('outside'), isFalse);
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

    ConferenceOnScreen invited(InvitedConferenceVideo? video, {ActiveCall? focused}) => ConferenceOnScreen.of(
      conference: const ConferenceState(),
      focusedCall: focused ?? host,
      invitedVideo: video,
      share: null,
    );

    test('fullScreenAllowed through the call it takes part by, answered and not held', () {
      expect(invited(withCamera).offersFullScreen, isTrue);
      expect(invited(listed).offersFullScreen, isFalse, reason: 'no picture');
      expect(invited(withCamera, focused: host.copyWith(held: true)).fullScreenAllowed, isFalse);
      expect(invited(withCamera, focused: outside).fullScreenAllowed, isFalse);
      expect(invited(withCamera, focused: outside).hasVideo, isTrue, reason: 'the room has it while away');
    });

    test('is named by its line, lists its participants by feed, and is nothing without a room', () {
      expect(invited(listed).identity, invited(withCamera, focused: outside).identity);
      expect(invited(listed).hasParticipant(InvitedConferenceVideo.idOf(3)), isTrue);
      expect(invited(listed).hasParticipant(InvitedConferenceVideo.idOf(4)), isFalse);
      final none = invited(null);
      expect(none.identity, isNull);
      expect(none.fullScreenAllowed, isFalse);
      expect(none.hasVideo, isFalse);
    });
  });
}

class _Camera extends Fake implements MediaStream {}
