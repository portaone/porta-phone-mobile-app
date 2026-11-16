import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import 'call_bloc_harness.dart';

/// Calling somebody into a call or a room from the call screen: a linked call
/// that joins the conversation once answered. Placing it and giving the
/// conversation back when it does not come up are the linked call's own (see
/// linked_call_test.dart); what is pinned here is what joining adds.
const _offer = {'type': 'offer', 'sdp': 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n'};

CallBlocHarness _harness({bool conferences = true}) =>
    CallBlocHarness(lines: 3, capabilities: CallCapabilitiesConfig(isConferenceEnabled: conferences));

/// Calls 200 into the conversation of [anchorCallId] and returns the new
/// call's id.
Future<String> _add(CallBlocHarness h, {required String anchorCallId}) async {
  h.bloc.add(CallControlEvent.participantCallPlaced(anchorCallId: anchorCallId, number: '200'));
  await h.settle(() => h.bloc.state.linkedCall != null);
  final callId = h.bloc.state.linkedCall!.callId;
  // The new call's connection, as the outgoing pipeline would have left it
  // once its offer was sent.
  h.peers.complete(callId, FakePeerConnection());
  return callId;
}

Future<void> _hangUp(CallBlocHarness h, String callId, int code) async {
  final line = h.bloc.state.retrieveActiveCall(callId)!.line;
  h.signaling.emit(HangupEvent(line: line, callId: callId, code: code, reason: 'test'));
  await h.settle(() => h.bloc.state.retrieveActiveCall(callId) == null && h.bloc.state.linkedCall == null);
}

Future<void> _answer(CallBlocHarness h, String callId) async {
  final line = h.bloc.state.retrieveActiveCall(callId)!.line;
  h.signaling.emit(AcceptedEvent(line: line, callId: callId));
  await h.settle(() => h.bloc.state.linkedCall == null || h.bloc.state.linkedCall!.awaitingRoom);
}

/// Room 7 with legs a and b, up: the merge acknowledged and the room's offer
/// answered.
Future<void> _roomUp(CallBlocHarness h) async {
  h.seedEstablishedCall('a', line: 0);
  h.seedEstablishedCall('b', line: 1);
  h.bloc.add(const CallControlEvent.merged(['a', 'b']));
  await pumpEventQueue();
  h.signaling.emit(
    ConferenceOfferEvent(
      room: 7,
      jsep: _offer,
      participants: const [
        ConferenceParticipant(line: 0, callId: 'a', muted: false),
        ConferenceParticipant(line: 1, callId: 'b', muted: false),
      ],
    ),
  );
  await h.settle(() => h.bloc.state.conference.phase == ConferencePhase.active);
  h.peerFactory.created.single.onConnectionState!(RTCPeerConnectionState.RTCPeerConnectionStateConnected);
  await pumpEventQueue();
}

void _setRoomPhase(CallBlocHarness h, ConferencePhase phase) {
  // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
  h.bloc.emit(h.bloc.state.copyWith(conference: h.bloc.state.conference.copyWith(phase: phase)));
}

List<({String callId, bool onHold})> _resumes(CallBlocHarness h, String callId) =>
    h.callkeep.held.where((it) => it.callId == callId && !it.onHold).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CallBlocHarness h;
  setUp(() => h = _harness());
  tearDown(() => h.close());

  group('into a call', () {
    test('holds the call and places a call that joins it', () async {
      h.seedEstablishedCall('b', line: 0);

      final c = await _add(h, anchorCallId: 'b');

      expect(h.callkeep.held, [(callId: 'b', onHold: true)]);
      expect(
        h.bloc.state.linkedCall,
        LinkedCall(callId: c, anchorCallId: 'b', purpose: LinkedCallPurpose.join, anchorWasLive: true),
      );
    });

    test('an answered call is merged with it, once', () async {
      h.seedEstablishedCall('b', line: 0);
      final c = await _add(h, anchorCallId: 'b');

      await _answer(h, c);

      final merges = h.signaling.requests.whereType<MergeRequest>().toList();
      expect(merges, hasLength(1));
      expect(merges.single.lines, [0, 1]);
      expect(h.bloc.state.linkedCall, isNull);
      expect(h.bloc.state.conference.legIds, {'b', c});
      expect(_resumes(h, 'b'), isEmpty);
    });

    test('a Merge pressed as the call is answered does not merge twice', () async {
      h.seedEstablishedCall('b', line: 0);
      final c = await _add(h, anchorCallId: 'b');

      h.signaling.emit(AcceptedEvent(line: 1, callId: c));
      h.bloc.add(CallControlEvent.merged(['b', c]));
      await h.settle(() => h.bloc.state.linkedCall == null);
      await h.settle(() => false);

      expect(h.signaling.requests.whereType<MergeRequest>(), hasLength(1));
    });

    test('a refused merge leaves the answered call as an ordinary one', () async {
      h.seedEstablishedCall('b', line: 0);
      final c = await _add(h, anchorCallId: 'b');
      h.signaling.failure = const SignalingErrorException(1, 500, 'conference_already_active');

      await _answer(h, c);

      expect(h.bloc.state.linkedCall, isNull);
      expect(h.bloc.state.retrieveActiveCall(c), isNotNull);
      expect(h.bloc.state.conference.isPresent, isFalse);
      expect(h.callkeep.endCalls, isEmpty);
      expect(_resumes(h, 'b'), isEmpty);
      expect(h.notifications.whereType<ConferenceRefusedNotification>(), hasLength(1));
    });

    test('a declined call gives the call back and says so', () async {
      h.seedEstablishedCall('b', line: 0);
      final c = await _add(h, anchorCallId: 'b');

      await _hangUp(h, c, 603);

      expect(_resumes(h, 'b'), hasLength(1));
      expect(h.notifications.whereType<LinkedCallFailedNotification>().map((it) => it.failure), [
        LinkedCallFailure.declined,
      ]);
    });
    test('a call gone by the time its merge is refused gives the call back', () async {
      // Every ending the bloc knows of is queued behind the join; this pins
      // what happens should one ever not be. The link has to outlive the join
      // so the give-back still finds it.
      h.seedEstablishedCall('b', line: 0);
      final c = await _add(h, anchorCallId: 'b');
      h.signaling.gate = Completer<void>();
      h.signaling.failure = const SignalingErrorException(1, 500, 'no_such_line');

      h.signaling.emit(AcceptedEvent(line: 1, callId: c));
      await h.settle(() => h.signaling.requests.whereType<MergeRequest>().isNotEmpty);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      h.bloc.emit(h.bloc.state.copyWithPopActiveCall(c));
      h.signaling.gate!.complete();
      await h.settle(() => _resumes(h, 'b').isNotEmpty);

      expect(h.bloc.state.linkedCall, isNull);
      expect(_resumes(h, 'b'), hasLength(1));
    });

    test('merged into a room while it rang, it is added to that room', () async {
      // The call was placed for a plain call; by the answer that call is a leg,
      // and a merge asked for a leg would be turned down without a word.
      h.seedEstablishedCall('b', line: 0);
      final c = await _add(h, anchorCallId: 'b');
      h.seedEstablishedCall('d', line: 2, held: true);
      h.bloc.add(const CallControlEvent.merged(['b', 'd']));
      await pumpEventQueue();
      h.signaling.emit(
        ConferenceOfferEvent(
          room: 7,
          jsep: _offer,
          participants: const [
            ConferenceParticipant(line: 0, callId: 'b', muted: false),
            ConferenceParticipant(line: 2, callId: 'd', muted: false),
          ],
        ),
      );
      await h.settle(() => h.bloc.state.conference.phase == ConferencePhase.active);
      h.peerFactory.created.single.onConnectionState!(RTCPeerConnectionState.RTCPeerConnectionStateConnected);
      await pumpEventQueue();

      await _answer(h, c);

      expect(h.signaling.requests.whereType<MergeRequest>(), hasLength(1), reason: 'only the one that built the room');
      expect(h.signaling.requests.whereType<ConferenceAddRequest>().map((it) => it.line), [1]);
      expect(h.bloc.state.conference.isLeg(c), isTrue);
    });
  });

  group('into the room, through one of its legs', () {
    test('holds no leg, and the answered call is added to the room', () async {
      await _roomUp(h);
      final heldBefore = h.callkeep.held.length;

      final c = await _add(h, anchorCallId: 'a');
      expect(h.bloc.state.linkedCall!.intoRoom, isTrue);
      expect(h.bloc.state.linkedCall!.anchorWasLive, isFalse);
      expect(h.callkeep.held.skip(heldBefore).where((it) => it.onHold), isEmpty);
      expect(h.bloc.state.retrieveActiveCall(c)!.line, 2);

      await _answer(h, c);

      expect(h.signaling.requests.whereType<ConferenceAddRequest>().map((it) => it.line), [2]);
      expect(h.signaling.requests.whereType<MergeRequest>(), hasLength(1), reason: 'only the one that built the room');
      expect(h.bloc.state.linkedCall, isNull);
      expect(h.bloc.state.conference.isLeg(c), isTrue);
    });

    test('a call answered while the room is on its way back joins once it is up', () async {
      await _roomUp(h);
      final c = await _add(h, anchorCallId: 'a');
      _setRoomPhase(h, ConferencePhase.rejoining);

      await _answer(h, c);

      expect(h.bloc.state.linkedCall?.awaitingRoom, isTrue);
      expect(h.signaling.requests.whereType<ConferenceAddRequest>(), isEmpty);

      _setRoomPhase(h, ConferencePhase.active);
      await h.settle(() => h.bloc.state.linkedCall == null);

      expect(h.signaling.requests.whereType<ConferenceAddRequest>().map((it) => it.line), [2]);
    });

    test('a failed call leaves the room as it was, and says so', () async {
      await _roomUp(h);
      final heldBefore = h.callkeep.held.length;
      final c = await _add(h, anchorCallId: 'a');

      await _hangUp(h, c, 603);

      expect(h.callkeep.held.skip(heldBefore), isEmpty);
      expect(h.bloc.state.conference.legIds, {'a', 'b'});
      expect(h.notifications.whereType<LinkedCallFailedNotification>().map((it) => it.failure), [
        LinkedCallFailure.declined,
      ]);
    });

    test('the leg it was placed through leaving does not untie it from the room', () async {
      await _roomUp(h);
      final c = await _add(h, anchorCallId: 'a');

      await _hangUp(h, 'a', 200);

      expect(h.bloc.state.conference.isPresent, isTrue);
      expect(h.bloc.state.linkedCall?.callId, c);
    });
  });

  group('the call placed is what the screen acts on while it rings', () {
    // The hangup, the microphone and the rest of the controls act on the
    // focused call. Left on the call it was placed from, the hangup ended that
    // call - or the whole room - and the new call went on ringing.
    test('beside the call it was placed from, and back on that call once it fails', () async {
      h.seedEstablishedCall('b', line: 0);
      h.bloc.add(const CallControlEvent.callSelected('b'));
      await pumpEventQueue();

      final c = await _add(h, anchorCallId: 'b');
      expect(h.bloc.state.focusedCall?.callId, c);

      await _hangUp(h, c, 487);
      await h.settle(() => _resumes(h, 'b').isNotEmpty);
      expect(h.bloc.state.focusedCall?.callId, 'b');
    });

    test('beside the room, and back on the room once it joins', () async {
      await _roomUp(h);
      expect(h.bloc.state.focusedCall?.callId, 'a');

      final c = await _add(h, anchorCallId: 'a');
      expect(h.bloc.state.focusedCall?.callId, c);
      expect(h.bloc.state.conference.isLeg(c), isFalse, reason: 'so the hangup ends the call, not the room');

      await _answer(h, c);
      expect(h.bloc.state.conference.isLeg(h.bloc.state.focusedCall!.callId), isTrue);
      expect(h.bloc.state.selectedCallId, isNot(c), reason: 'a room gone later must not hand the focus to it');
      expect(h.bloc.state.placedCallFocus, isNull);
    });
  });

  group('the offer', () {
    // What a browser-grade WebRTC stack offers: opus, redundancy, G.722 and
    // the G.711 pair, comfort noise and DTMF.
    const webrtcOffer =
        'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n'
        'm=audio 9 UDP/TLS/RTP/SAVPF 111 63 9 0 8 13 110 126\r\nc=IN IP4 0.0.0.0\r\n'
        'a=rtpmap:111 opus/48000/2\r\na=fmtp:111 minptime=10;useinbandfec=1\r\n'
        'a=rtpmap:63 red/48000/2\r\na=fmtp:63 111/111\r\n'
        'a=rtpmap:9 G722/8000\r\na=rtpmap:0 PCMU/8000\r\na=rtpmap:8 PCMA/8000\r\n'
        'a=rtpmap:13 CN/8000\r\na=rtpmap:110 telephone-event/48000\r\na=rtpmap:126 telephone-event/8000\r\n';

    /// Lets the platform start [callId] and returns the audio line of the
    /// offer it went out with.
    Future<String> offeredAudio(String callId) async {
      final call = h.bloc.state.retrieveActiveCall(callId)!;
      h.bloc.performStartCall(callId, call.handle, null, false);
      await h.settle(() => h.signaling.requests.whereType<OutgoingCallRequest>().any((it) => it.callId == callId));
      final sdp = h.signaling.requests
          .whereType<OutgoingCallRequest>()
          .singleWhere((it) => it.callId == callId)
          .jsep['sdp'];
      return (sdp as String).split('\r\n').firstWhere((line) => line.startsWith('m=audio'));
    }

    setUp(() {
      h.seedSignalingReady();
      h.peerFactory.offerSdp = webrtcOffer;
    });

    test('of a call placed to join carries only the codecs the room mixes', () async {
      // The server leaves a call on G.722 out of the room and closes a room
      // left with one call; a callee that speaks only G.722 turns this offer
      // down instead.
      h.seedEstablishedCall('b', line: 0);
      h.bloc.add(const CallControlEvent.participantCallPlaced(anchorCallId: 'b', number: '200'));
      await h.settle(() => h.bloc.state.linkedCall != null);

      expect(await offeredAudio(h.bloc.state.linkedCall!.callId), 'm=audio 9 UDP/TLS/RTP/SAVPF 111 0 8 13 110 126');
    });

    /// Has the signalling session start again, which renegotiates the one
    /// call that is up, and returns the audio line of that offer.
    Future<String> renegotiatedAudio() async {
      h.reconnect();
      await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);
      final update = h.signaling.requests.whereType<UpdateRequest>().single;
      // The server takes it, so nothing is left waiting on the answer.
      h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
      await pumpEventQueue();
      return (update.jsep['sdp'] as String).split('\r\n').firstWhere((line) => line.startsWith('m=audio'));
    }

    test('of a leg of the room renegotiating carries only the codecs the room mixes', () async {
      h.seedEstablishedCall('a', line: 0, offerSdp: webrtcOffer);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      h.bloc.emit(
        h.bloc.state.copyWith(
          conference: const ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'a': 0}),
        ),
      );

      expect(await renegotiatedAudio(), 'm=audio 9 UDP/TLS/RTP/SAVPF 111 0 8 13 110 126');
    });

    test('of the far end, answered by a leg, gets only the codecs the room mixes in the answer', () async {
      // The far end re-offers with G.722 first; answered as it comes, the leg
      // would move onto it and out of the room.
      const answer =
          'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n'
          'm=audio 9 UDP/TLS/RTP/SAVPF 9 8 13 126\r\nc=IN IP4 0.0.0.0\r\n'
          'a=rtpmap:9 G722/8000\r\na=rtpmap:8 PCMA/8000\r\na=rtpmap:13 CN/8000\r\na=rtpmap:126 telephone-event/8000\r\n';
      final peer = h.seedEstablishedCall('a', line: 0, answerSdp: answer);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      h.bloc.emit(
        h.bloc.state.copyWith(
          conference: const ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'a': 0}),
        ),
      );

      h.signaling.emit(
        const UpdatingCallEvent(
          line: 0,
          callId: 'a',
          callee: '100',
          caller: '200',
          jsep: {'type': 'offer', 'sdp': 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 9 8 13 126\r\n'},
        ),
      );
      await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);
      final update = h.signaling.requests.whereType<UpdateRequest>().single;
      h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
      await pumpEventQueue();

      final sdp = h.signaling.requests.whereType<UpdateRequest>().single.jsep['sdp'] as String;
      expect(
        sdp.split('\r\n').firstWhere((line) => line.startsWith('m=audio')),
        'm=audio 9 UDP/TLS/RTP/SAVPF 8 13 126',
      );
      // What the leg sends is taken from the offer as set: G.722 is out of it
      // too, not only out of the answer.
      expect(
        peer.remoteDescriptions.last.sdp!.split('\r\n').firstWhere((line) => line.startsWith('m=audio')),
        'm=audio 9 UDP/TLS/RTP/SAVPF 8 13 126',
      );
    });

    test('of the far end, answered by a leg, keeps a room codec the person disabled for ordinary calls', () async {
      // PCMA is off in the person's list for ordinary calls and on in the
      // room's. The far end re-offers G.722 and PCMA: the leg sends PCMA, the
      // first room codec of the offer as set, so the answer must name it too,
      // or the far end would be left with comfort noise and DTMF alone.
      const ordinary = [
        (option: RTPCodecProfile.opus, enabled: true),
        (option: RTPCodecProfile.g722, enabled: true),
        (option: RTPCodecProfile.pcmu, enabled: true),
        (option: RTPCodecProfile.pcma, enabled: false),
      ];
      final settings = EncodingSettings(audioProfiles: ordinary);
      h.close();
      h = CallBlocHarness(
        lines: 3,
        capabilities: const CallCapabilitiesConfig(isConferenceEnabled: true),
        sdpMunger: ModifyWithEncodingSettings(
          _CustomSettings(settings),
          const EncodingConfig(bypassConfig: false, configurationAllowed: true, defaultPresetOverride: _noOverride),
          _CustomPreset(),
        ),
      );
      h.seedSignalingReady();
      const answer =
          'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n'
          'm=audio 9 UDP/TLS/RTP/SAVPF 8 13 126\r\nc=IN IP4 0.0.0.0\r\n'
          'a=rtpmap:8 PCMA/8000\r\na=rtpmap:13 CN/8000\r\na=rtpmap:126 telephone-event/8000\r\n';
      final peer = h.seedEstablishedCall('a', line: 0, answerSdp: answer);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      h.bloc.emit(
        h.bloc.state.copyWith(
          conference: const ConferenceState(room: 7, phase: ConferencePhase.active, legs: {'a': 0}),
        ),
      );

      h.signaling.emit(
        const UpdatingCallEvent(
          line: 0,
          callId: 'a',
          callee: '100',
          caller: '200',
          jsep: {
            'type': 'offer',
            'sdp':
                'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 9 8 13 126\r\n'
                'a=rtpmap:9 G722/8000\r\na=rtpmap:8 PCMA/8000\r\na=rtpmap:13 CN/8000\r\n'
                'a=rtpmap:126 telephone-event/8000\r\n',
          },
        ),
      );
      await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);
      final update = h.signaling.requests.whereType<UpdateRequest>().single;
      h.signaling.emit(UpdatedEvent(transaction: update.transaction, line: update.line, callId: update.callId));
      await pumpEventQueue();

      String audioLine(String sdp) => sdp.split('\r\n').firstWhere((line) => line.startsWith('m=audio'));
      expect(audioLine(peer.remoteDescriptions.last.sdp!), 'm=audio 9 UDP/TLS/RTP/SAVPF 8 13 126');
      expect(audioLine(update.jsep['sdp'] as String), 'm=audio 9 UDP/TLS/RTP/SAVPF 8 13 126');
    });

    test('of a call outside the room renegotiating is left as it is', () async {
      h.seedEstablishedCall('c', line: 2, offerSdp: webrtcOffer);

      expect(await renegotiatedAudio(), 'm=audio 9 UDP/TLS/RTP/SAVPF 111 63 9 0 8 13 110 126');
    });

    test('of an ordinary call is left as it is', () async {
      h.bloc.add(const CallControlEvent.started(number: '200', video: false));
      await h.settle(() => h.bloc.state.activeCalls.isNotEmpty);

      expect(
        await offeredAudio(h.bloc.state.activeCalls.single.callId),
        'm=audio 9 UDP/TLS/RTP/SAVPF 111 63 9 0 8 13 110 126',
      );
    });
  });

  test('a conversation that can no longer take somebody gets no call', () async {
    h.seedEstablishedCall('b', line: 0);
    h.seedEstablishedCall('d', line: 1);
    h.seedEstablishedCall('e', line: 2);

    h.bloc.add(const CallControlEvent.participantCallPlaced(anchorCallId: 'b', number: '200'));
    await h.settle(() => h.notifications.isNotEmpty);

    expect(h.callkeep.startCalls, isEmpty);
    expect(h.callkeep.held, isEmpty);
    expect(h.bloc.state.linkedCall, isNull);
  });

  test('a server that builds no rooms gets no call', () async {
    await h.close();
    h = _harness(conferences: false);
    h.seedEstablishedCall('b', line: 0);

    h.bloc.add(const CallControlEvent.participantCallPlaced(anchorCallId: 'b', number: '200'));
    await h.settle(() => h.notifications.isNotEmpty);

    expect(h.callkeep.startCalls, isEmpty);
    expect(h.bloc.state.linkedCall, isNull);
  });

  test('picking who to call steps the screen aside', () async {
    h.bloc.add(const CallControlEvent.linkedCallPickingStarted());
    await h.settle(() => h.bloc.state.minimized == true);

    expect(h.bloc.state.minimized, isTrue);
  });
}

class _CustomSettings implements EncodingSettingsRepository {
  _CustomSettings(this.settings);

  final EncodingSettings settings;

  @override
  EncodingSettings getEncodingSettings() => settings;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CustomPreset implements EncodingPresetRepository {
  @override
  EncodingPreset? getEncodingPreset({EncodingPreset? defaultValue}) => EncodingPreset.custom;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _noOverride = DefaultPresetOverride(
  audioBitrate: null,
  videoBitrate: null,
  ptime: null,
  maxptime: null,
  opusSamplingRate: null,
  opusBitrate: null,
  opusStereo: null,
  opusDtx: null,
  removeStaticAudioRtpMaps: null,
  remapTE8payloadTo101: null,
);
