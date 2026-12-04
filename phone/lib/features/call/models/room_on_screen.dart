import 'package:flutter/foundation.dart';

import 'active_call.dart';
import 'conference_state.dart';
import 'invited_conference_video.dart';
import 'screen_share_status.dart';

/// The room the call screen is about, as the screen weighs it: this client's
/// own room, or one somebody else holds that this client takes part in
/// through one of its calls.
///
/// One answer for every place that asks: the control that opens the room in
/// full screen is offered by [offersFullScreen], and a phone's screen opens
/// and closes the room's pages by the same rule (RoomPages).
@immutable
class RoomOnScreen {
  const RoomOnScreen._({
    required this.key,
    required this.applies,
    required this.hasPicture,
    required ConferenceState conference,
    required InvitedConferenceVideo? shown,
  }) : _conference = conference,
       _shown = shown;

  /// The room of [conference] while this client holds one, else the room of
  /// [invitedVideo] ([share] is the share that goes to it).
  factory RoomOnScreen.of({
    required ConferenceState conference,
    required ActiveCall focusedCall,
    required InvitedConferenceVideo? invitedVideo,
    required ScreenShareStatus? share,
  }) {
    final shown = InvitedConferenceVideo.roomOf(
      invitedVideo,
      hosts: conference.isPresent,
      focusedLine: focusedCall.line,
    );
    if (conference.isPresent) {
      return RoomOnScreen._(
        key: ('hosted', conference.room),
        applies: !focusedCall.isIncomingRinging && conference.isLeg(focusedCall.callId),
        hasPicture: conference.hasVideo || share != null,
        conference: conference,
        shown: shown,
      );
    }
    return RoomOnScreen._(
      key: invitedVideo == null ? null : ('invited', invitedVideo.line),
      applies: shown != null && !focusedCall.isIncomingRinging && !focusedCall.held,
      hasPicture: invitedVideo?.hasVideo ?? false,
      conference: conference,
      shown: shown,
    );
  }

  /// Names the room, so a choice made about it holds for that room only: this
  /// client's own by the room the server gave it, somebody else's by the line
  /// of the call this client takes part through. `null` while there is no
  /// room.
  final Object? key;

  /// Whether the room may be in full screen now: the focused call is one of
  /// its legs - or, in somebody else's room, this client's part in it,
  /// answered and not held - and nothing rings.
  final bool applies;

  /// Whether the room has a picture - a camera or a shared screen, this
  /// client's own included - whether or not it [applies] now.
  final bool hasPicture;

  final ConferenceState _conference;

  /// Somebody else's room while the screen is about it.
  final InvitedConferenceVideo? _shown;

  /// Whether the control that opens the room in full screen is offered: the
  /// room [applies] and has a picture to show. A room of voices only stays on
  /// the default screen, where its list says more about who is in it than the
  /// tiles' avatars would.
  bool get offersFullScreen => applies && hasPicture;

  /// Whether [id] names somebody of the room: a leg of this client's own, or a
  /// participant somebody else's room lists.
  bool lists(String id) =>
      _conference.isLeg(id) ||
      (_shown?.participants.any((participant) => InvitedConferenceVideo.idOf(participant.feed) == id) ?? false);
}
