import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:webtrit_phone/models/contact.dart';

import 'participant_camera.dart';

/// One participant of a room this client was invited to, as the room lists
/// them: this client has no call with anybody but the host to know them by.
@immutable
class InvitedParticipant {
  const InvitedParticipant({
    required this.feed,
    this.name,
    this.number,
    this.contact,
    this.host = false,
    this.muted = false,
  });

  /// The participant's feed: the host is 1, the far end of the host's line N
  /// is N + 2.
  final int feed;

  /// The name the room gives; `null` where it gives none.
  final String? name;

  /// The participant's number as the room gives it; `null` where it gives
  /// none.
  final String? number;

  /// This client's contact with [number], as an ordinary call with the
  /// participant would find it; `null` while none is found.
  final Contact? contact;

  /// Whether the participant holds the room.
  final bool host;

  /// Whether the host muted the participant for everyone.
  final bool muted;

  @override
  bool operator ==(Object other) =>
      other is InvitedParticipant &&
      other.feed == feed &&
      other.name == name &&
      other.number == number &&
      other.contact == contact &&
      other.host == host &&
      other.muted == muted;

  @override
  int get hashCode => Object.hash(feed, name, number, contact, host, muted);

  @override
  String toString() => 'InvitedParticipant($feed, $name)';
}

/// The room this client was invited to as the far end of the host's call
/// (protocol section 19): who is in it, the cameras and screens it receives,
/// by feed, and its own camera as it is published there.
///
/// Kept apart from `ConferenceState`, which is the room this client hosts: an
/// invited client has no room of its own, no legs and no mixer.
@immutable
class InvitedConferenceVideo {
  const InvitedConferenceVideo({
    required this.line,
    this.participants = const [],
    this.feeds = const {},
    this.screens = const {},
    this.undecodable = const {},
    this.presenter,
    this.speaking = const {},
    this.self,
    this.selfVideo,
  });

  /// The line of the call through which this client takes part.
  final int line;

  /// Everyone else in the room, the host first, whether they send video or
  /// not; empty until the room lists them.
  final List<InvitedParticipant> participants;

  /// The video this client receives, by feed: the host is 1, the far end of
  /// the host's line N is N + 2. A participant who shares a screen is here by
  /// the screen, in place of the camera it stands in for.
  final Map<int, ParticipantCamera> feeds;

  /// The feeds of [feeds] that carry a shared screen.
  final Set<int> screens;

  /// The participants whose video comes in a format this phone cannot decode,
  /// by feed, for the screens to say so.
  final Set<int> undecodable;

  /// Whoever shares a screen, as the room says; `null` while nobody does.
  final int? presenter;

  /// The feeds the room shows as speaking, this client's own ([self]) among
  /// them while it talks; empty while nobody is.
  final Set<int> speaking;

  /// This client's own feed in the room; `null` before the room's first list.
  final int? self;

  /// Whether the room shows this client itself as speaking.
  bool get selfSpeaks => self != null && speaking.contains(self);

  /// Whether the room shows the participant on [feed] as speaking.
  bool speaks(int feed) => speaking.contains(feed);

  /// This client's camera in the room; `null` while it is not published.
  final MediaStream? selfVideo;

  /// Whether the room carries any video at all, this client's own included.
  /// Video this phone cannot decode counts: its tiles say so, and only the full screen shows them.
  bool get hasVideo => feeds.isNotEmpty || selfVideo != null || undecodable.isNotEmpty;

  /// [invited] while the screen is about it: this client holds no room of its
  /// own ([hosts]), the focused call ([focusedLine]) is the one it takes part
  /// through, and the room has listed who is in it. `null` otherwise.
  static InvitedConferenceVideo? roomOf(
    InvitedConferenceVideo? invited, {
    required bool hosts,
    required int? focusedLine,
  }) {
    if (invited == null || hosts || invited.participants.isEmpty) return null;
    return focusedLine == invited.line ? invited : null;
  }

  /// The name a screen knows the participant on [feed] by, where a host's
  /// room names its participants by their calls.
  static String idOf(int feed) => 'feed-$feed';

  /// The shared screen that takes the main place: the presenter's, else the
  /// first one received; `null` while nobody shares.
  int? get mainScreenFeed {
    if (screens.isEmpty) return null;
    final presenter = this.presenter;
    if (presenter != null && screens.contains(presenter)) return presenter;
    return screens.reduce((a, b) => a < b ? a : b);
  }

  InvitedConferenceVideo withParticipants(List<InvitedParticipant> participants) => InvitedConferenceVideo(
    line: line,
    participants: participants,
    feeds: feeds,
    screens: screens,
    undecodable: undecodable,
    presenter: presenter,
    speaking: speaking,
    self: self,
    selfVideo: selfVideo,
  );

  InvitedConferenceVideo withSpeaking(Set<int> speaking) => InvitedConferenceVideo(
    line: line,
    participants: participants,
    feeds: feeds,
    screens: screens,
    undecodable: undecodable,
    presenter: presenter,
    speaking: speaking,
    self: self,
    selfVideo: selfVideo,
  );

  @override
  bool operator ==(Object other) =>
      other is InvitedConferenceVideo &&
      other.line == line &&
      listEquals(other.participants, participants) &&
      mapEquals(other.feeds, feeds) &&
      setEquals(other.screens, screens) &&
      setEquals(other.undecodable, undecodable) &&
      other.presenter == presenter &&
      setEquals(other.speaking, speaking) &&
      other.self == self &&
      other.selfVideo == selfVideo;

  @override
  int get hashCode => Object.hash(
    line,
    Object.hashAll(participants),
    Object.hashAllUnordered(feeds.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(screens),
    Object.hashAllUnordered(undecodable),
    presenter,
    Object.hashAllUnordered(speaking),
    self,
    selfVideo,
  );

  @override
  String toString() =>
      'InvitedConferenceVideo(line: $line, participants: ${participants.map((p) => p.feed).toList()}, '
      'feeds: ${feeds.keys.toList()}, self: ${selfVideo != null})';
}
