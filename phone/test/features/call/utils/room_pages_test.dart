import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../view/call_active_scaffold_harness.dart';

/// Which of the room's pages a phone shows: the tiles open by themselves once
/// a room, when its first picture shows up, and are the user's after that.
void main() {
  final anna = makeCall(callId: 'anna', acceptedTime: DateTime(2024));
  final outside = makeCall(callId: 'outside', acceptedTime: DateTime(2024)).copyWith(line: 2);
  final voices = ConferenceState(phase: ConferencePhase.active, room: 7, legs: const {'anna': 0, 'boris': 1});
  final cameras = voices.copyWith(
    videoFeeds: {2: ParticipantCamera(stream: _Camera(), trackId: 'boris-video')},
  );
  final nextRoom = cameras.copyWith(room: 8);

  RoomOnScreen room(ConferenceState conference, {ActiveCall? focused}) =>
      RoomOnScreen.of(conference: conference, focusedCall: focused ?? anna, invitedVideo: null, share: null);

  test('a picture showing up opens the tiles by itself, once', () {
    final pages = RoomPages(room(voices));
    expect(pages.follow(room(voices)), isFalse, reason: 'a room of voices stays on the default screen');
    expect(pages.open, isFalse);

    expect(pages.follow(room(cameras)), isTrue);
    expect(pages.open, isTrue);
    expect(pages.follow(room(cameras)), isFalse, reason: 'already open');
  });

  test('a screen that comes up over a room with a picture starts on the default screen', () {
    final pages = RoomPages(room(cameras));
    expect(pages.follow(room(cameras)), isFalse);
    expect(pages.open, isFalse);

    pages.openByHand(room(cameras));
    expect(pages.open, isTrue);
  });

  test('a call outside the room closes the tiles, and they stay closed after it', () {
    final pages = RoomPages(room(voices))..follow(room(cameras));
    pages.openParticipant('boris');

    expect(pages.follow(room(cameras, focused: outside)), isFalse);
    expect(pages.open, isFalse);
    expect(pages.participant, isNull);

    expect(pages.follow(room(cameras)), isFalse, reason: 'the tiles open by themselves once a room');
    expect(pages.open, isFalse);
  });

  test('closed by hand or opened by hand, the room does not open by itself again; the next room does', () {
    final pages = RoomPages(room(voices))..follow(room(cameras));
    pages.close();
    expect(pages.follow(room(cameras)), isFalse);

    pages.openByHand(room(cameras, focused: outside));
    expect(pages.open, isFalse, reason: 'not while the focus is outside the room');
    pages.openByHand(room(cameras));
    expect(pages.open, isTrue);
    pages.follow(room(cameras, focused: outside));
    expect(pages.follow(room(cameras)), isFalse);

    expect(pages.follow(room(nextRoom)), isTrue, reason: 'the next room opens by itself again');
  });

  test('a participant who leaves the room takes his page with him', () {
    final pages = RoomPages(room(voices))..follow(room(cameras));
    pages.openParticipant('boris');
    expect(pages.participant, 'boris');

    pages.follow(room(cameras.copyWith(legs: const {'anna': 0})));
    expect(pages.participant, isNull);
    expect(pages.open, isTrue);

    pages.openParticipant('anna');
    pages.closeParticipant();
    expect(pages.participant, isNull);
  });
}

class _Camera extends Fake implements MediaStream {}
