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
/// and closes the room's pages by the same rule (ConferenceFullScreenOpenState).
@immutable
class ConferenceOnScreen {
  const ConferenceOnScreen._({
    required this.identity,
    required this.fullScreenAllowed,
    required this.hasVideo,
    required ConferenceState conference,
    required InvitedConferenceVideo? invited,
  }) : _conference = conference,
       _invited = invited;

  /// The room of [conference] while this client holds one, else the room of
  /// [invitedVideo] ([share] is the share that goes to it).
  factory ConferenceOnScreen.of({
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
      return ConferenceOnScreen._(
        identity: ('hosted', conference.room),
        fullScreenAllowed: !focusedCall.isIncomingRinging && conference.isLeg(focusedCall.callId),
        hasVideo: conference.hasVideo || share != null,
        conference: conference,
        invited: shown,
      );
    }
    return ConferenceOnScreen._(
      identity: invitedVideo == null ? null : ('invited', invitedVideo.line),
      fullScreenAllowed: shown != null && !focusedCall.isIncomingRinging && !focusedCall.held,
      hasVideo: invitedVideo?.hasVideo ?? false,
      conference: conference,
      invited: shown,
    );
  }

  /// Names the room, so a choice made about it holds for that room only: this
  /// client's own by the room the server gave it, somebody else's by the line
  /// of the call this client takes part through. `null` while there is no
  /// room.
  final Object? identity;

  /// Whether the room may be in full screen now: the focused call is one of
  /// its legs - or, in somebody else's room, this client's part in it,
  /// answered and not held - and nothing rings.
  final bool fullScreenAllowed;

  /// Whether the room has video - a camera or a shared screen, this
  /// client's own included - whether or not [fullScreenAllowed] now.
  final bool hasVideo;

  final ConferenceState _conference;

  /// Somebody else's room while the screen is about it.
  final InvitedConferenceVideo? _invited;

  /// Whether the control that opens the room in full screen is offered: the
  /// room is [fullScreenAllowed] and has video to show. A room of voices only
  /// stays on the default screen, where its list says more about who is in it
  /// than the tiles' avatars would.
  bool get offersFullScreen => fullScreenAllowed && hasVideo;

  /// Whether [id] names somebody of the room: a leg of this client's own, or a
  /// participant somebody else's room lists.
  bool hasParticipant(String id) =>
      _conference.isLeg(id) ||
      (_invited?.participants.any((participant) => InvitedConferenceVideo.idOf(participant.feed) == id) ?? false);
}
