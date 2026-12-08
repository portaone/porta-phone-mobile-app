import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'call_bloc_harness.dart';

/// A call the far end put into a conference without video (`conference_joined` video false):
/// marked until `conference_left` of the same room, set anew by every handshake, and offered with
/// no camera.
void main() {
  late CallBlocHarness h;

  setUp(() => h = CallBlocHarness());
  tearDown(() => h.close());

  bool marked(String callId) => h.bloc.state.conferenceWithoutVideo.contains(callId);

  StateHandshake handshake(List<Line?> lines, {ConferenceGuestInfo? guest}) => StateHandshake(
    keepaliveInterval: const Duration(seconds: 30),
    timestamp: 0,
    registration: const Registration(status: RegistrationStatus.registered),
    lines: lines,
    presenceInfos: const [],
    dialogInfos: const [],
    guestLine: null,
    conferenceGuest: guest,
  );

  Line line(String callId) => Line(
    callId: callId,
    callLogs: [CallEventLog(timestamp: 0, callEvent: AcceptedEvent(line: 0, callId: callId))],
  );

  test('conference_joined marks the call on its line until conference_left of the same room', () async {
    h.seedEstablishedCall('a');

    h.signaling.emit(const ConferenceJoinedEvent(room: 7, line: 0, host: 'Host'));
    await h.settle(() => marked('a'));
    expect(marked('a'), isTrue);

    h.signaling.emit(const ConferenceLeftEvent(room: 6, line: 0));
    await h.settle(() => false);
    expect(marked('a'), isTrue, reason: 'another room');

    h.signaling.emit(const ConferenceLeftEvent(room: 7, line: 0));
    await h.settle(() => !marked('a'));
    expect(marked('a'), isFalse);
  });

  test('the call that ends takes its mark with it', () async {
    h.seedEstablishedCall('a');
    h.signaling.emit(const ConferenceJoinedEvent(room: 7, line: 0));
    await h.settle(() => marked('a'));

    h.signaling.emit(const HangupEvent(line: 0, callId: 'a', code: 200, reason: 'OK'));
    await h.settle(() => h.bloc.state.retrieveActiveCall('a') == null && !marked('a'));

    expect(h.bloc.state.retrieveActiveCall('a'), isNull);
    expect(marked('a'), isFalse);
  });

  test('conference_joined with video is the room invitation, not this mark', () async {
    h.seedEstablishedCall('a');

    h.signaling.emit(const ConferenceJoinedEvent(room: 7, line: 0, video: true));
    await h.settle(() => false);

    expect(marked('a'), isFalse);
  });

  test('the handshake sets the marks anew: a conference_left missed meanwhile clears it', () async {
    h.seedEstablishedCall('a');

    h.signaling.emitHandshake(handshake([line('a')], guest: const ConferenceGuestInfo(room: 7, line: 0, video: false)));
    await h.settle(() => marked('a'));
    expect(marked('a'), isTrue);

    h.signaling.emitHandshake(handshake([line('a')]));
    await h.settle(() => !marked('a'));
    expect(marked('a'), isFalse);
  });

  test('a camera that is off is not turned on in such a call; one that is on can be turned off', () async {
    final peer = h.seedEstablishedCall('a', video: true);
    final camera = FakeMediaStreamTrack(kind: 'video', id: 'camera-a')..enabled = false;
    unawaited(h.bloc.state.retrieveActiveCall('a')!.localStream!.addTrack(camera));
    unawaited(peer.addTrack(camera));
    h.signaling.emit(const ConferenceJoinedEvent(room: 7, line: 0));
    await h.settle(() => marked('a'));

    h.bloc.add(const CallControlEvent.cameraEnabled('a', true));
    await h.settle(() => false);
    expect(camera.enabled, isFalse);

    camera.enabled = true;
    h.bloc.add(const CallControlEvent.cameraEnabled('a', false));
    await h.settle(() => !camera.enabled);
    expect(camera.enabled, isFalse);
  });

  test('nor is the screen offered', () async {
    h.seedEstablishedCall('a');
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    h.bloc.emit(h.bloc.state.copyWith(screenShareSupported: true));
    expect(h.bloc.state.canShareScreen('a'), isTrue);

    h.signaling.emit(const ConferenceJoinedEvent(room: 7, line: 0));
    await h.settle(() => marked('a'));

    expect(h.bloc.state.canShareScreen('a'), isFalse);
  });
}
