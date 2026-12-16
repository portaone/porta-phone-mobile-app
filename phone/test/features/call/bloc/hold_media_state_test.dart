import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';

import 'call_bloc_harness.dart';

/// A held call tells its far end that no video goes on, and the camera's state again once it is
/// resumed: the re-INVITE of a hold reaches the far end as an ordinary update, so its screen would
/// keep the last frame it got. The far end of an answered call - whichever side dialled - takes
/// that word as the remote camera's state, which hides the picture behind the avatar.
void main() {
  late CallBlocHarness h;

  setUp(() => h = CallBlocHarness(capabilities: const CallCapabilitiesConfig(isPeerMessageEnabled: true)));
  tearDown(() => h.close());

  /// An answered video call with its camera on.
  FakeMediaStreamTrack seedVideoCall(String callId) {
    final peer = h.seedEstablishedCall(callId, video: true);
    final camera = FakeMediaStreamTrack(kind: 'video', id: 'camera-$callId');
    unawaited(h.bloc.state.retrieveActiveCall(callId)!.localStream!.addTrack(camera));
    unawaited(peer.addTrack(camera));
    return camera;
  }

  ActiveCall call(String callId) => h.bloc.state.retrieveActiveCall(callId)!;

  List<bool> announced() => h.signaling.requests.whereType<MediaStatePeerMessageRequest>().map((r) => r.video).toList();

  Future<void> setHeld(String callId, bool onHold) async {
    await h.bloc.performSetHeld(callId, onHold);
    await h.settle(() => call(callId).held == onHold);
  }

  group('the holding side', () {
    test('a hold announces no video and a resume the camera on again', () async {
      seedVideoCall('a');

      await setHeld('a', true);
      expect(announced(), [false]);

      await setHeld('a', false);
      expect(announced(), [false, true]);
    });

    test('a call whose camera is off is announced without video on resume', () async {
      final camera = seedVideoCall('a');
      camera.enabled = false;

      await setHeld('a', true);
      await setHeld('a', false);

      expect(announced(), [false, false]);
    });

    test('a voice call announces no video either way', () async {
      h.seedEstablishedCall('a');

      await setHeld('a', true);
      await setHeld('a', false);

      expect(announced(), [false, false]);
    });

    test('the camera turned on while held is not announced until the resume', () async {
      final camera = seedVideoCall('a');
      camera.enabled = false;
      await setHeld('a', true);

      h.bloc.add(const CallControlEvent.cameraEnabled('a', true));
      await h.settle(() => announced().length == 2);
      expect(announced(), [false, false], reason: 'a held call sends no picture');

      await setHeld('a', false);
      expect(announced().last, isTrue);
    });

    test('a hold lost with the signaling announces nothing', () async {
      seedVideoCall('a');
      h.signaling.failure = NotConnectedException();

      await h.bloc.performSetHeld('a', true);
      await h.settle(() => false);

      expect(call('a').held, isFalse);
      expect(announced(), isEmpty);
    });
  });

  group('a hand-over', () {
    Future<void> handOver(String referrer, String replace) async {
      final b = call(referrer);
      final c = call(replace);
      h.bloc.add(CallControlEvent.attendedTransferSubmitted(referrerCall: b, replacedCall: c));
      await h.settle(() => call(referrer).transfer != null);
    }

    test('withdraws the word a held call gave: its far end goes on with somebody else', () async {
      h.seedEstablishedCall('b', line: 0, held: true, video: true);
      h.seedEstablishedCall('c', line: 1, number: '300', video: true);

      await handOver('b', 'c');

      final told = h.signaling.requests.whereType<MediaStatePeerMessageRequest>().toList();
      expect(told.map((r) => (r.callId, r.video)), [('b', true)]);
    });

    test('the live call, which was told nothing, is told nothing', () async {
      h.seedEstablishedCall('b', line: 0, video: true);
      h.seedEstablishedCall('c', line: 1, number: '300', video: true);

      await handOver('b', 'c');

      expect(announced(), isEmpty);
    });
  });

  group('a blind hand-over', () {
    Future<void> handOver(String callId) async {
      h.bloc.add(CallControlEvent.blindTransferInitiated(callId));
      await h.settle(() => call(callId).transfer != null);
      h.bloc.add(const CallControlEvent.blindTransferSubmitted(number: '300'));
      await h.settle(() => h.signaling.requests.whereType<TransferRequest>().isNotEmpty);
      await h.settle(() => false);
    }

    test('withdraws the word a held call gave: its far end goes on with somebody else', () async {
      h.seedEstablishedCall('b', held: true, video: true);

      await handOver('b');

      final told = h.signaling.requests.whereType<MediaStatePeerMessageRequest>().toList();
      expect(told.map((r) => (r.callId, r.video)), [('b', true)]);
    });

    test('the live call, which was told nothing, is told nothing', () async {
      h.seedEstablishedCall('b', video: true);

      await handOver('b');

      expect(announced(), isEmpty);
    });

    test('a transfer lost with the signaling withdraws nothing: the call stays held here', () async {
      h.seedEstablishedCall('b', held: true, video: true);
      h.bloc.add(const CallControlEvent.blindTransferInitiated('b'));
      await h.settle(() => call('b').transfer != null);
      h.signaling.failure = NotConnectedException();

      h.bloc.add(const CallControlEvent.blindTransferSubmitted(number: '300'));
      await h.settle(() => call('b').transfer == null);

      expect(announced(), isEmpty);
      expect(call('b').held, isTrue);
    });
  });

  group('the held side', () {
    for (final direction in [CallDirection.incoming, CallDirection.outgoing]) {
      test('an answered ${direction.name} call takes the far end\'s word', () async {
        h.seedEstablishedCall('a', video: true, direction: direction);

        h.signaling.emit(const MediaStatePeerMessageEvent(line: 0, callId: 'a', video: false));
        await h.settle(() => call('a').remoteCameraEnabled == false);
        expect(call('a').remoteCameraEnabled, isFalse);

        h.signaling.emit(const MediaStatePeerMessageEvent(line: 0, callId: 'a', video: true));
        await h.settle(() => call('a').remoteCameraEnabled == true);
        expect(call('a').remoteCameraEnabled, isTrue);
        expect(call('a').video, isTrue, reason: 'the local camera intent is not touched');
      });
    }
  });
}
