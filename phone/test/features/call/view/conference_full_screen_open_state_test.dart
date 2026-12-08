import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/call/view/conference_full_screen_open_state.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'call_active_scaffold_harness.dart';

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

  ConferenceOnScreen room(ConferenceState conference, {ActiveCall? focused}) =>
      ConferenceOnScreen.of(conference: conference, focusedCall: focused ?? anna, invitedVideo: null, share: null);

  test('a picture showing up opens the tiles by itself, once', () {
    final pages = ConferenceFullScreenOpenState(room(voices));
    expect(pages.update(room(voices)), isFalse, reason: 'a room of voices stays on the default screen');
    expect(pages.isOpen, isFalse);

    expect(pages.update(room(cameras)), isTrue);
    expect(pages.isOpen, isTrue);
    expect(pages.update(room(cameras)), isFalse, reason: 'already open');
  });

  test('a screen that comes up over a room with a picture starts on the default screen', () {
    final pages = ConferenceFullScreenOpenState(room(cameras));
    expect(pages.update(room(cameras)), isFalse);
    expect(pages.isOpen, isFalse);

    pages.openByUser(room(cameras));
    expect(pages.isOpen, isTrue);
  });

  test('a call outside the room closes the tiles, and they stay closed after it', () {
    final pages = ConferenceFullScreenOpenState(room(voices))..update(room(cameras));
    pages.openParticipant('boris');

    expect(pages.update(room(cameras, focused: outside)), isFalse);
    expect(pages.isOpen, isFalse);
    expect(pages.participant, isNull);

    expect(pages.update(room(cameras)), isFalse, reason: 'the tiles open by themselves once a room');
    expect(pages.isOpen, isFalse);
  });

  test('closed by hand or opened by hand, the room does not open by itself again; the next room does', () {
    final pages = ConferenceFullScreenOpenState(room(voices))..update(room(cameras));
    pages.close();
    expect(pages.update(room(cameras)), isFalse);

    pages.openByUser(room(cameras, focused: outside));
    expect(pages.isOpen, isFalse, reason: 'not while the focus is outside the room');
    pages.openByUser(room(cameras));
    expect(pages.isOpen, isTrue);
    pages.update(room(cameras, focused: outside));
    expect(pages.update(room(cameras)), isFalse);

    expect(pages.update(room(nextRoom)), isTrue, reason: 'the next room opens by itself again');
  });

  test('a participant who leaves the room takes his page with him', () {
    final pages = ConferenceFullScreenOpenState(room(voices))..update(room(cameras));
    pages.openParticipant('boris');
    expect(pages.participant, 'boris');

    pages.update(room(cameras.copyWith(legs: const {'anna': 0})));
    expect(pages.participant, isNull);
    expect(pages.isOpen, isTrue);

    pages.openParticipant('anna');
    pages.closeParticipant();
    expect(pages.participant, isNull);
  });
}

class _Camera extends Fake implements MediaStream {}
