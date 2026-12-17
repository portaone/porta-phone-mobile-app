import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/conference/conference_room.dart';
import 'package:webtrit_phone/features/call/conference/conference_room_ports.dart';
import 'package:webtrit_phone/features/call/models/active_call.dart';
import 'package:webtrit_phone/features/call/models/call_audio.dart';
import 'package:webtrit_phone/features/call/models/conference_membership_plan.dart';
import 'package:webtrit_phone/features/call/models/conference_state.dart';
import 'package:webtrit_phone/features/call/models/invited_conference_video.dart';
import 'package:webtrit_phone/features/call/models/jsep_value.dart';
import 'package:webtrit_phone/features/call/models/call_processing_status.dart';
import 'package:webtrit_phone/features/call/services/call_signaling.dart';
import 'package:webtrit_phone/models/call_direction.dart';
import 'package:webtrit_phone/models/feature_access/call_config.dart';
import 'package:webtrit_phone/models/feature_access/encoding_config.dart';

import '../bloc/call_bloc_harness.dart';

/// The conference room with its owner stood in for: what it is given are
/// plain values and fakes. It imports the room's own files; the fakes come
/// from the bloc's harness, where every call test finds them. How the room behaves inside CallBloc, with real
/// calls around it, is in conference_flow_test.dart and its neighbours.
const _offer = {'type': 'offer', 'sdp': 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n'};

ActiveCall _call(String callId, int line) => ActiveCall(
  direction: CallDirection.outgoing,
  line: line,
  callId: callId,
  handle: const CallkeepHandle.number('100'),
  createdTime: DateTime(2026),
  video: false,
  processingStatus: CallProcessingStatus.connected,
  acceptedTime: DateTime(2026),
);

/// The owner's calls and state, as far as the room asks.
class _Calls implements ConferenceCalls {
  final Map<String, ActiveCall> byId = {};

  final List<({String callId, CallAudio audio})> audio = [];
  final List<String> restored = [];
  String? codec = 'opus';
  bool onAnotherCall = false;

  /// The calls the server is said to take off hold as they join.
  Set<String> serverUnheld = {};

  /// The mute changes the server's list is said to bring.
  Map<String, bool> muteChanges = {};

  @override
  ConferenceState conference = const ConferenceState();

  @override
  ActiveCall? call(String callId) => byId[callId];

  @override
  String? focusedCallId;

  @override
  bool get canMerge => byId.length >= 2;

  @override
  Map<String, int> mergeableLines(Iterable<String> callIds) => {
    for (final callId in callIds)
      if (byId[callId]?.line case final line? when !conference.isLeg(callId)) callId: line,
  };

  @override
  ConferenceMembershipPlan membershipFrom(List<ConferenceParticipant> participants) => ConferenceMembershipPlan(
    legs: {for (final participant in participants) participant.callId: participant.line},
    adopted: [
      for (final participant in participants)
        if (!conference.isLeg(participant.callId)) participant.callId,
    ],
    vanished: [
      for (final callId in conference.legIds)
        if (!participants.any((participant) => participant.callId == callId)) callId,
    ],
    unheld: [
      for (final participant in participants)
        if (serverUnheld.contains(participant.callId)) participant.callId,
    ],
    muteChanges: muteChanges,
  );

  @override
  bool get hostIsOnAnotherCall => onAnotherCall;

  @override
  Future<bool> restoreAudio(String callId) async {
    restored.add(callId);
    return byId.containsKey(callId);
  }

  @override
  Future<bool> applyAudio(String callId, CallAudio wanted) async {
    audio.add((callId: callId, audio: wanted));
    return byId.containsKey(callId);
  }

  @override
  Future<String?> audioCodecInUse(String callId) async => codec;

  @override
  Iterable<ActiveCall> get all => byId.values;
}

void main() {
  late _Calls calls;
  late FakeSignalingModule signaling;
  late FakeCallkeep callkeep;
  late List<ConferenceNotice> notifications;
  late List<ConferenceCommand> commands;
  late List<ConferenceStep> steps;
  late List<ConferenceUpdate> updates;
  late ManualOfferDeadline deadline;
  InvitedConferenceVideo? invited;
  late ConferenceRoom room;

  /// The owner's side of a write: the room's part of it lands in the state
  /// the room reads back.
  void write(ConferenceUpdate update) {
    updates.add(update);
    if (update.conference case final conference?) calls.conference = conference;
    for (final callId in update.unheld) {
      final call = calls.byId[callId];
      if (call != null) calls.byId[callId] = call.copyWith(held: false);
    }
    if (update.invitedVideo case (:final value)) invited = value;
    for (final entry in update.transitions.entries) {
      final call = calls.byId[entry.key];
      if (call != null) calls.byId[entry.key] = call.copyWith(transition: entry.value);
    }
  }

  /// The room under test; [video] where the server's rooms carry video.
  ConferenceRoom newRoom({bool video = false}) => ConferenceRoom(
    calls: calls,
    signaling: ModuleCallSignaling(signaling, events: const Stream.empty()),
    callkeep: callkeep,
    capabilities: CallCapabilitiesConfig(
      isConferenceEnabled: true,
      isConferenceRejoinEnabled: true,
      isPeerMessageEnabled: true,
      isConferenceVideoEnabled: video,
    ),
    onCommand: commands.add,
    onStep: steps.add,
    onNotice: notifications.add,
    onError: RecordingCallErrorReporter().handle,
    factory: FakePeerConnectionFactory(),
    userMediaBuilder: FakeUserMediaBuilder(),
    assemblyTimeout: const Duration(seconds: 30),
    offerDeadlineTimer: deadline.createTimer,
    audioCodecs: EncodingConfig.defaultConferenceAudioCodecs,
    contactLookup: (_) async => null,
  );

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    calls = _Calls()
      ..byId['a'] = _call('a', 0)
      ..byId['b'] = _call('b', 1);
    signaling = FakeSignalingModule();
    callkeep = FakeCallkeep();
    notifications = [];
    commands = [];
    steps = [];
    updates = [];
    deadline = ManualOfferDeadline();
    invited = null;
    room = newRoom();
  });

  tearDown(() async {
    room.dispose();
    await room.teardown();
  });

  Future<void> merged() async {
    await room.merge(['a', 'b'], write, source: 'test');
    await room.onOffer(
      room: 7,
      jsep: JsepValue(_offer),
      participants: const [
        ConferenceParticipant(line: 0, callId: 'a'),
        ConferenceParticipant(line: 1, callId: 'b'),
      ],
      write: write,
    );
    await pumpEventQueue();
  }

  test('a room that ends with the host on another call hands every leg back held', () async {
    await merged();
    calls
      ..focusedCallId = 'b'
      ..onAnotherCall = true;

    await room.onTerminated(room: 7, write: write);

    final holds = {for (final command in commands.whereType<SetCallHeldCommand>()) command.callId: command.held};
    expect(holds, {'a': true, 'b': true});
  });

  test('a deadline that passes after the owner closed is nobody\'s', () async {
    // The owner closes while the merge is on its way: its ack still arrives,
    // and arms a deadline the closed owner no longer cancels.
    signaling.gate = Completer<void>();
    final merging = room.merge(['a', 'b'], write, source: 'test');
    await pumpEventQueue();
    room.dispose();
    signaling.gate!.complete();
    await merging;
    expect(deadline.isArmed, isTrue);

    deadline.pass();

    expect(steps, isEmpty);
  });

  test('a room that is forgotten is gone from the state, and the server is not told', () async {
    await merged();
    signaling.requests.clear();

    await room.forget(write);

    expect(calls.conference.isPresent, isFalse);
    expect(signaling.requests, isEmpty);
    expect(commands, isEmpty);
  });

  group('the room\'s video', () {
    setUp(() async {
      room.dispose();
      await room.teardown();
      room = newRoom(video: true);
    });

    test('a room refused its video says so in the state, and asks nothing more of it', () async {
      await merged();
      await room.takeStep(steps.whereType<AnswerTakenStep>().single, write);
      await pumpEventQueue();
      signaling.requests.clear();

      await room.takeStep(const VideoDisabledStep(), write);
      await room.video.setCamera(true);
      await pumpEventQueue();

      expect(calls.conference.videoDisabled, isTrue);
      expect(signaling.requests, isEmpty);
    });

    Future<void> takeVideoSteps() async {
      for (final step in steps.whereType<VideoFeedsChangedStep>().toList()) {
        await room.takeStep(step, write);
      }
      steps.clear();
    }

    test('a call that stays keeps the invitation', () async {
      await room.video.onEvent(const ConferenceVideoInviteEvent(room: 9, line: 1));
      await pumpEventQueue();
      await takeVideoSteps();

      room.video.onCallsChanged([0, 1], hostsRoom: false);
      await pumpEventQueue();

      expect(steps, isEmpty);
      expect(invited?.line, 1);
    });

    test('a merge that waits for the conference codecs keeps the invitation', () async {
      await room.video.onEvent(const ConferenceVideoInviteEvent(room: 9, line: 1));
      await pumpEventQueue();
      await takeVideoSteps();
      calls.codec = 'PCMA';

      expect(await room.merge(['a', 'b'], write, source: 'test'), isFalse);
      await pumpEventQueue();
      await takeVideoSteps();

      expect(signaling.requests.whereType<MergeRequest>(), isEmpty);
      expect(signaling.requests.whereType<ConferenceVideoLeaveRequest>(), isEmpty);
      expect(invited?.line, 1);
    });

    test('a merge of calls that cannot be merged keeps the invitation', () async {
      await room.video.onEvent(const ConferenceVideoInviteEvent(room: 9, line: 1));
      await pumpEventQueue();
      await takeVideoSteps();
      calls.byId.remove('b');

      await room.merge(['a', 'b'], write, source: 'test');
      await pumpEventQueue();
      await takeVideoSteps();

      expect(signaling.requests.whereType<ConferenceVideoLeaveRequest>(), isEmpty);
      expect(invited?.line, 1);
    });

    test('an invitation to a call that is not here is ignored', () async {
      await room.video.onEvent(const ConferenceVideoInviteEvent(room: 9, line: 5));
      await pumpEventQueue();

      expect(signaling.requests, isEmpty);
      expect(steps, isEmpty);
    });
  });
}
