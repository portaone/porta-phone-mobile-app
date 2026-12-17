import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';

import 'call_bloc_harness.dart';

/// An update of the far end whose offer has no voice codec the person enabled
/// is refused with 488 and leaves the call as it was, where the core names the
/// request (`decline_update` of the system info); a core that does not, or a
/// server that does not take the refusal, gets the answer as before.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pcmuOnly = {
    'type': 'offer',
    'sdp':
        'v=0\r\no=- 2 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=audio 9 RTP/AVP 0 101\r\n'
        'a=rtpmap:0 PCMU/8000\r\na=rtpmap:101 telephone-event/8000\r\n',
  };

  /// [fakeTime]: built inside fakeAsync, where the test closes it itself.
  CallBlocHarness harness({
    bool coreDeclinesUpdates = true,
    Duration replyWait = const Duration(milliseconds: 50),
    bool fakeTime = false,
  }) {
    final h = CallBlocHarness(
      declineUpdateReplyWait: replyWait,
      capabilities: CallCapabilitiesConfig(isUpdateDeclineEnabled: coreDeclinesUpdates),
      sdpSanitizer: RemoteSdpSanitizer(
        settings: () => EncodingSettings(
          audioProfiles: const [
            (option: RTPCodecProfile.opus, enabled: false),
            (option: RTPCodecProfile.g722, enabled: true),
            (option: RTPCodecProfile.pcmu, enabled: false),
            (option: RTPCodecProfile.pcma, enabled: false),
          ],
        ),
      ),
    );
    if (!fakeTime) addTearDown(h.close);
    return h;
  }

  void updateWith(CallBlocHarness h, Map<String, String> jsep) =>
      h.signaling.emit(UpdatingCallEvent(line: 0, callId: 'a', callee: '100', caller: '200', jsep: jsep));

  test('an update offering only disabled codecs is declined with 488 and the call stays as it was', () {
    fakeAsync((async) {
      final h = harness(fakeTime: true);
      final peer = h.seedEstablishedCall('a', line: 0);
      final before = peer.remoteDescriptions.length;

      updateWith(h, pcmuOnly);
      async.flushMicrotasks();
      expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), hasLength(1));
      // The refusal is taken when the media server sends no error for it within
      // the harness's declineUpdateReplyWait (50 ms of fake time).
      async.elapse(const Duration(milliseconds: 100));

      final refusal = h.signaling.requests.whereType<DeclineUpdateRequest>().single;
      expect(refusal.callId, 'a');
      expect(refusal.code, 488);
      expect(h.signaling.requests.whereType<UpdateRequest>(), isEmpty);
      expect(peer.remoteDescriptions.length, before);
      expect(h.bloc.state.retrieveActiveCall('a')?.updating, isFalse);
      // Nothing of the refused update was taken: the platform was not told of it.
      expect(h.callkeep.updateReports, isEmpty);

      unawaited(h.close());
      async.flushMicrotasks();
    });
  });

  test('the server\'s word that the update is declined ends the wait at once', () async {
    // A wait no test could sit out: only the event can end it.
    final h = harness(replyWait: const Duration(minutes: 5));
    final peer = h.seedEstablishedCall('a', line: 0);
    final before = peer.remoteDescriptions.length;

    updateWith(h, pcmuOnly);
    await h.settle(() => h.signaling.requests.whereType<DeclineUpdateRequest>().isNotEmpty);
    final refusal = h.signaling.requests.whereType<DeclineUpdateRequest>().single;
    h.signaling.emit(UpdateDeclinedEvent(transaction: refusal.transaction, line: 0, callId: 'a', code: 488));
    await pumpEventQueue();

    // The queue of updates is free: a second update of the far end is taken.
    updateWith(h, pcmuOnly);
    await h.settle(() => h.signaling.requests.whereType<DeclineUpdateRequest>().length == 2);
    final second = h.signaling.requests.whereType<DeclineUpdateRequest>().last;
    h.signaling.emit(UpdateDeclinedEvent(transaction: second.transaction, line: 0, callId: 'a', code: 488));
    await pumpEventQueue();

    expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), hasLength(2));
    expect(h.signaling.requests.whereType<UpdateRequest>(), isEmpty);
    expect(peer.remoteDescriptions.length, before);
  });

  test('a leg of a conference offered a codec of the room is not refused for the person\'s ordinary list', () async {
    // PCMA is off for ordinary calls and is what the room mixes.
    const pcmaOnly = {
      'type': 'offer',
      'sdp':
          'v=0\r\no=- 2 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=audio 9 RTP/AVP 9 8 101\r\n'
          'a=rtpmap:9 G722/8000\r\na=rtpmap:8 PCMA/8000\r\na=rtpmap:101 telephone-event/8000\r\n',
    };
    final h = harness();
    final peer = h.seedEstablishedCall('a', line: 0);
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    h.bloc.emit(
      h.bloc.state.copyWith(
        conference: const ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'a': 0}),
      ),
    );

    updateWith(h, pcmaOnly);
    await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);
    final update = h.signaling.requests.whereType<UpdateRequest>().single;
    h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
    await pumpEventQueue();

    expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), isEmpty);
    // The offer as set: the room's PCMA kept, G.722 - enabled for ordinary
    // calls, not mixed - out.
    expect(
      peer.remoteDescriptions.last.sdp!.split('\r\n').firstWhere((line) => line.startsWith('m=audio')),
      'm=audio 9 RTP/AVP 8 101',
    );
  });

  test('a core that does not name the request is not sent it: the update is answered as before', () async {
    // Such a core closes the signaling on a request it does not know, and the
    // call would be lost over the refusal.
    final h = harness(coreDeclinesUpdates: false);
    final peer = h.seedEstablishedCall('a', line: 0);
    final before = peer.remoteDescriptions.length;

    updateWith(h, pcmuOnly);
    await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);

    final update = h.signaling.requests.whereType<UpdateRequest>().single;
    h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
    await h.settle(() => h.bloc.state.retrieveActiveCall('a')?.updating == false);

    expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), isEmpty);
    expect(peer.remoteDescriptions.length, before + 1);
  });

  test('a server that does not take the refusal gets the answer as before', () async {
    final h = harness();
    h.seedEstablishedCall('a', line: 0);
    h.signaling.failureFor = (request) => request is DeclineUpdateRequest ? Exception('unknown call request') : null;

    updateWith(h, pcmuOnly);
    await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);

    final update = h.signaling.requests.whereType<UpdateRequest>().single;
    h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
    await pumpEventQueue();

    expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), hasLength(1));
  });

  test('a media server that refuses the refusal gets the answer as before', () async {
    final h = harness();
    h.seedEstablishedCall('a', line: 0);

    updateWith(h, pcmuOnly);
    await h.settle(() => h.signaling.requests.whereType<DeclineUpdateRequest>().isNotEmpty);
    final refusal = h.signaling.requests.whereType<DeclineUpdateRequest>().single;
    h.signaling.emit(
      CallErrorEvent(transaction: refusal.transaction, line: 0, callId: 'a', code: 400, reason: 'Unknown request'),
    );
    await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);

    expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), hasLength(1));
    final update = h.signaling.requests.whereType<UpdateRequest>().single;
    expect(update.callId, 'a');
    h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
    await h.settle(() => h.bloc.state.retrieveActiveCall('a')?.updating == false);

    expect(h.bloc.state.retrieveActiveCall('a')?.updating, isFalse);
  });

  test('a refusal lost with the signaling leaves the update unanswered, not answered with no voice', () {
    fakeAsync((async) {
      final h = harness(fakeTime: true);
      final peer = h.seedEstablishedCall('a', line: 0);
      final before = peer.remoteDescriptions.length;
      h.signaling.failureFor = (request) => request is DeclineUpdateRequest
          ? const SignalingTransactionTerminateByDisconnectException(1, 'tx', 1006, null)
          : null;

      updateWith(h, pcmuOnly);
      async.flushMicrotasks();
      expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), hasLength(1));
      // Longer than declineUpdateReplyWait: nothing may follow the lost refusal.
      async.elapse(const Duration(milliseconds: 100));

      expect(h.signaling.requests.whereType<DeclineUpdateRequest>(), hasLength(1));
      expect(h.signaling.requests.whereType<UpdateRequest>(), isEmpty);
      expect(peer.remoteDescriptions.length, before);

      unawaited(h.close());
      async.flushMicrotasks();
    });
  });
}
