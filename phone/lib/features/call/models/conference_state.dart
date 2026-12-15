import 'package:collection/collection.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:signaling/signaling.dart';

import 'participant_camera.dart';

part 'conference_state.freezed.dart';

/// Where the conference room stands, from this client's side.
enum ConferencePhase {
  /// No room: calls are held and resumed one at a time.
  none,

  /// The merge was acknowledged; the legs are quiet and the room's offer is
  /// awaited.
  assembling,

  /// The room's offer was answered: the legs are mixed on the server.
  active,

  /// The host's connection to the room was lost while the room stands: the
  /// legs go on being mixed on the server, and the host is on his way back in
  /// over a new connection. To the user it is the same room.
  rejoining,
}

/// The conference room this client hosts, as the app knows it.
///
/// Membership of a call is a derived fact - [isLeg] over [legs] - rather than
/// a flag on the call itself: [ActiveCall] is copied in dozens of places, and
/// a second source of truth would drift. The server's participant list is
/// kept as sent ([participants], the host is never in it); [legs] is the
/// client's own record of which calls it merged, known from the merge's
/// acknowledgement, before the room's offer arrives.
@freezed
class ConferenceState with _$ConferenceState {
  const ConferenceState({
    this.room,
    this.phase = ConferencePhase.none,
    this.legs = const {},
    this.participants = const [],
    this.selfMuted = false,
    this.videoFeeds = const {},
    this.selfVideo,
    this.videoDisabled = false,
    this.screens = const {},
    this.undecodableVideo = const {},
    this.presenter,
    this.speaker,
  });

  /// The room the server assigned, from the conference offer; `null` before it.
  final int? room;

  final ConferencePhase phase;

  /// The calls merged into the room, by call id, with the line each is on.
  final Map<String, int> legs;

  /// The server's participant list as last sent. The host is not in it.
  final List<ConferenceParticipant> participants;

  /// Whether the host's own microphone is muted towards the room.
  final bool selfMuted;

  /// The cameras this client receives from the video room, by feed
  /// (`ConferenceVideoSession`); empty without a video room.
  final Map<int, ParticipantCamera> videoFeeds;

  /// The host's own camera as it is published to the video room; `null`
  /// while it is not.
  final MediaStream? selfVideo;

  /// The server refused this room's video with `video_disabled`: it has no
  /// video room, whatever the server's rooms have in general, and is audio
  /// only to its end.
  final bool videoDisabled;

  /// The screens this client receives from the video room, by feed: a
  /// participant who shares one sends it in place of his camera.
  final Map<int, ParticipantCamera> screens;

  /// The participants whose video the room sends in a format this phone
  /// cannot decode, by feed, for the screens to say so.
  final Set<int> undecodableVideo;

  /// The feed the room calls its presenter: whoever shares a screen, the
  /// latest of them when several do; `null` while nobody does. It may be this
  /// client itself, whose own screen it does not receive.
  final int? presenter;

  /// The feed the room shows as speaking: whoever started talking last, held
  /// for a moment after each change so that the highlight does not flicker;
  /// silence does not clear it. `null` while nobody has spoken. It may be the
  /// host himself ([hostFeed]).
  final int? speaker;

  /// The host's own feed in his room: the far ends of his lines come after it
  /// ([videoOfLine]).
  static const hostFeed = 1;

  /// Whether the room shows the host himself as speaking.
  bool get hostSpeaks => speaker == hostFeed;

  /// Whether the room shows the far end of [line] as speaking.
  bool speaks(int line) => speaker == line + 2;

  /// The feed whose screen goes in the main place: the presenter's, or another
  /// one received while the presenter's is not - his own, or not arrived yet.
  int? get mainScreenFeed => screens.containsKey(presenter) ? presenter : screens.keys.firstOrNull;

  /// The screen to show in the main place ([mainScreenFeed]).
  ParticipantCamera? get mainScreen => screens[mainScreenFeed];

  /// Whether the room carries any video at all, the host's own included.
  /// Video this phone cannot decode counts: its tiles say so, and only the full screen shows them.
  bool get hasVideo => videoFeeds.isNotEmpty || selfVideo != null || screens.isNotEmpty || undecodableVideo.isNotEmpty;

  /// The camera of the far end of [line], when the room sends one: the far
  /// end of the host's line N is feed N + 2.
  ParticipantCamera? videoOfLine(int line) => videoFeeds[line + 2];

  /// Whether the room sends the far end of [line] video in a format this phone cannot decode
  /// ([undecodableVideo]).
  bool videoUndecodableOfLine(int line) => undecodableVideo.contains(line + 2);

  /// A room exists, whether still assembling or already active.
  bool get isPresent => phase != ConferencePhase.none;

  /// The host is not in the room yet, or not any more, and the offer that
  /// lets him in has not been answered.
  bool get awaitsOffer => phase == ConferencePhase.assembling || phase == ConferencePhase.rejoining;

  /// Whether an event naming [room] is about the room this client holds.
  ///
  /// Before the offer this room has no id of its own, and the server's
  /// terminal events for a room it never named carry none either, so
  /// anything unnamed is taken as this one. A named one that differs
  /// describes a room this client is not in.
  bool concerns(int? room) => room == null || this.room == null || room == this.room;

  /// Whether [callId] is one of the room's legs.
  bool isLeg(String callId) => legs.containsKey(callId);

  /// The room's legs, by call id.
  Set<String> get legIds => legs.keys.toSet();

  /// Whether the server has announced [callId] as a participant - the point
  /// from which a mute for it is accepted rather than refused as not ready.
  bool isReady(String callId) => participants.any((participant) => participant.callId == callId);

  /// Whether the server reports [callId] muted in the room.
  bool participantMuted(String callId) =>
      participants.firstWhereOrNull((participant) => participant.callId == callId)?.muted ?? false;
}
