import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../extensions/extensions.dart';
import '../models/models.dart';
import '../utils/utils.dart';
import '../view/call_screen_styles.dart';
import 'call_controls_landscape.dart';
import 'call_controls_portrait.dart';
import 'call_crm_button.dart';
import 'call_toolbar_status.dart';
import 'popup_menu.dart';
import 'screen_share_mark.dart';

/// Everything the call screen presents and dispatches, bundled once: the calls
/// on screen, the display state around them, and the intent callbacks the
/// controls fire. One object travels from the screen into its arrangement -
/// the phone's layouts and action area, the watch's face and pages - so a new
/// control means one new field instead of a change in every constructor on
/// the way.
class CallScreenParams {
  const CallScreenParams({
    required this.activeCalls,
    required this.focusedCall,
    required this.availableAudioDevices,
    required this.callConfig,
    required this.interactionsEnabled,
    required this.remotePictureShown,
    required this.onCallSelected,
    required this.onKeypadToggle,
    required this.onCameraChanged,
    required this.onCameraPermissionDeniedPressed,
    required this.onMutedChanged,
    required this.onAudioDeviceChanged,
    required this.onBlindTransferInitiated,
    required this.onAttendedTransferInitiated,
    required this.onAttendedTransferSubmitted,
    required this.onHeldChanged,
    required this.onKeyPressed,
    required this.onHangup,
    required this.onAccept,
    required this.dtmfInput,
    this.voiceNoiseReductionFailed = false,
    this.conference = const ConferenceState(),
    this.invitedVideo,
    this.conferenceParked = false,
    this.onConversationSwitched,
    this.onMerge,
    this.onConferenceAdd,
    this.linkedCall,
    this.handOver,
    this.canStartAttendedTransfer = false,
    this.onConferenceSelfMuted,
    this.onConferenceParticipantMuted,
    this.onConferenceParticipantHangup,
    this.openConferenceFullScreen,
    this.onConferenceCameraChanged,
    this.onConferenceCameraSwitched,
    this.onConferenceScreenShare,
    this.roomScreenShare,
    this.screenShareHoldsCamera = false,
    this.inConferenceWithoutVideo = false,
    this.audioDevice,
    this.contactResolver,
    this.keypadShown = false,
    this.addParticipantAvailability = AddParticipantAvailability.hidden,
    this.onAddParticipant,
    this.onAddParticipantCancelled,
    this.crmButton,
    this.onCrmOpened,
  });

  final List<ActiveCall> activeCalls;

  /// Whether the voice noise reduction asked for did not start on the open microphone.
  final bool voiceNoiseReductionFailed;

  /// The call the info block and the action area act on; the roster highlights
  /// its row.
  final ActiveCall focusedCall;

  final List<CallAudioDevice> availableAudioDevices;
  final CallCapabilitiesConfig callConfig;

  /// Whether anything that talks to the server may be pressed at all. It goes
  /// down while a previous action is still settling, while signaling is not
  /// ready and while a call is being renegotiated.
  final bool interactionsEnabled;

  /// Whether the picture of the focused call's other person is on the screen
  /// behind the controls; without one the avatar takes its place. Decided by
  /// the screen, which owns the frame probe and knows whose video it keeps
  /// off the screen (a held call's, or the current call's while another one
  /// is focused).
  final bool remotePictureShown;

  final ValueChanged<String> onCallSelected;
  final ValueChanged<bool> onKeypadToggle;
  final ValueChanged<bool> onCameraChanged;
  final VoidCallback onCameraPermissionDeniedPressed;
  final ValueChanged<bool> onMutedChanged;
  final ValueChanged<CallAudioDevice> onAudioDeviceChanged;
  final VoidCallback onBlindTransferInitiated;
  final VoidCallback onAttendedTransferInitiated;

  /// Sends the transfer of the entry picked in the menu (see [HandOverEntry]):
  /// its referrer call handed over to its replace call.
  final void Function(ActiveCall referrerCall, ActiveCall replacedCall) onAttendedTransferSubmitted;
  final ValueChanged<bool> onHeldChanged;
  final ValueChanged<String> onKeyPressed;
  final VoidCallback onHangup;
  final VoidCallback onAccept;

  /// Merges the calls into a conference, or `null` while this set cannot be
  /// merged - which shows the control disabled rather than hiding it.
  /// Whether it is offered at all is [CallCapabilitiesConfig.isConferenceEnabled]
  /// of [callConfig].
  final VoidCallback? onMerge;

  /// The room, when there is one. While it stands the panel takes the
  /// roster's place and the controls that act on a single call act on the
  /// room instead - the microphone above all, which belongs to the room and
  /// not to any one leg.
  final ConferenceState conference;

  /// The video of somebody else's room this client was invited to through one
  /// of its calls; the camera control of that call is the room's.
  final InvitedConferenceVideo? invitedVideo;

  /// The room somebody else holds, while the screen is about it: the focused
  /// call is the one this client takes part in it through, and the room has
  /// listed who is in it. `null` in a room of this client's own.
  InvitedConferenceVideo? get invitedRoom =>
      InvitedConferenceVideo.roomOf(invitedVideo, hosts: conference.isPresent, focusedLine: focusedCall.line);

  /// The room the screen is about, as the screen weighs it.
  ConferenceOnScreen get conferenceOnScreen => ConferenceOnScreen.of(
    conference: conference,
    focusedCall: focusedCall,
    invitedVideo: invitedVideo,
    share: roomScreenShare,
  );

  /// Whether the room has stood aside for a call outside it
  /// ([CallState.conferenceMustPark]). The action area needs no branch of its
  /// own for it - the focus has already moved to that call - but the panel says
  /// so, and the room's own mute is not offered while it is silent anyway.
  final bool conferenceParked;

  /// Moves the user between the room and a call outside it; `null` where the
  /// screen has no room to move between.
  final ValueChanged<String>? onConversationSwitched;

  /// The call placed on behalf of another one, while one is being placed
  /// (see [CallState.linkedCall]). For an attended transfer it names both
  /// calls of the transfer, so the menu offers that one hand-over rather than
  /// every held call as a possible target.
  final LinkedCall? linkedCall;

  /// The hand-over the transfer menu offers (see [CallState.handOverFor]), or
  /// `null` while there is none.
  final HandOver? handOver;

  /// Whether an attended transfer can be started for the focused call (see
  /// [CallState.canLinkCallTo]); the control is offered disabled otherwise.
  final bool canStartAttendedTransfer;

  /// Brings the calls outside the room into it; `null` while none of them
  /// can join, which shows the control disabled rather than hiding it.
  final VoidCallback? onConferenceAdd;

  /// Opens the room in full screen, wherever [conferenceOnScreen] offers it.
  final VoidCallback? openConferenceFullScreen;

  /// The control that opens the room in full screen; `null` where
  /// [conferenceOnScreen] does not offer it - a room of voices, a ringing
  /// call, the focus outside the room.
  VoidCallback? get onConferenceFullScreen => conferenceOnScreen.offersFullScreen ? openConferenceFullScreen : null;

  /// Publishes this client's camera to the room's video, or takes it off.
  final ValueChanged<bool>? onConferenceCameraChanged;

  /// Switches the camera published to the room.
  final VoidCallback? onConferenceCameraSwitched;

  /// Starts showing the phone's screen to the room (`true`) or stops it (`false`); `null` where it
  /// cannot be started and none runs: a phone that cannot share, a room without video.
  final ValueChanged<bool>? onConferenceScreenShare;

  /// Where the share to the room the screen is about stands: the host's to his own
  /// ([CallState.roomScreenShare]), or this client's to the room it was invited to; `null` while none.
  final ScreenShareStatus? roomScreenShare;

  /// Whether a screen share holds the focused call's own video sender: its camera control is then
  /// the screen's to hold.
  final bool screenShareHoldsCamera;

  /// Whether the far end put the focused call into a conference without video: video sent on it
  /// reaches nobody, so its camera cannot be turned on and its screen not shared.
  final bool inConferenceWithoutVideo;

  /// Whether somebody can be called into the conversation on the screen;
  /// see [CallState.addParticipantAvailability].
  final AddParticipantAvailability addParticipantAvailability;

  /// Sends the person to the lists to choose somebody to call in.
  final VoidCallback? onAddParticipant;

  /// Gives up on the call placed to join while it rings.
  final VoidCallback? onAddParticipantCancelled;

  /// The CRM button, while it is offered for the focused call; null hides it.
  final CrmButtonConfig? crmButton;

  /// Opens the CRM page for the focused call.
  final VoidCallback? onCrmOpened;

  /// Who is being called in, while the call placed to join still rings: the
  /// name the call shows, or its number. Null once it is answered - the
  /// person is talking then, and ending the call is the hangup's to do, not
  /// a cancel's.
  String? get addParticipantPendingName {
    final linked = linkedCall;
    if (linked == null || linked.purpose != LinkedCallPurpose.join) return null;
    for (final call in activeCalls) {
      if (call.callId == linked.callId) return call.wasAccepted ? null : call.nameOrNumber;
    }
    return null;
  }

  /// Whether the call placed to join, under way or about to be started from
  /// the focused call, goes into the room rather than into a single call.
  bool get addParticipantIntoRoom {
    final linked = linkedCall;
    if (linked != null && linked.purpose == LinkedCallPurpose.join) return linked.intoRoom;
    return conference.isLeg(focusedCall.callId);
  }

  final ValueChanged<bool>? onConferenceSelfMuted;
  final void Function(String callId, bool muted)? onConferenceParticipantMuted;
  final ValueChanged<String>? onConferenceParticipantHangup;

  final CallAudioDevice? audioDevice;

  /// Resolves the remote number to a contact for the avatar shown in place of
  /// the video.
  final ContactResolver? contactResolver;

  /// Whether a large picture of the far end has anybody to be of.
  ///
  /// One picture can only be of one person: with several calls the roster
  /// rows carry a picture each, and a large one of whichever row happens to
  /// be focused would say less while taking the room they need. A live remote
  /// picture is already showing that person, so the avatar stands down for it.
  ///
  /// Each layout adds what is true of itself alone - portrait gives the space
  /// to the open keypad, landscape needs the width - but the part that is
  /// about the calls is decided once, or a new condition reaches one layout
  /// and not the other.
  ///
  /// Somebody else's room has rows with a picture each too, the host's among them.
  bool get largeAvatarHasSubject => activeCalls.length < 2 && !remotePictureShown && invitedRoom == null;

  /// Whether a room's panel is what the screen is about - this client's own
  /// room or one somebody else holds: it can hold more than the screen does,
  /// so each layout gives it a slot that scrolls.
  bool get roomPanelShown => conference.isPresent || invitedRoom != null;

  final bool keypadShown;

  /// The digits typed on the open keypad. One buffer for both orientations:
  /// the screen owns it and the displays only listen, so rotation can neither
  /// lose nor duplicate digits, and a keypress repaints the digits alone
  /// instead of rebuilding the whole call screen.
  final ValueListenable<String> dtmfInput;
}

/// Everything the user can press during a call: the toolbar, the call
/// information and the action area, laid out for the current orientation.
///
/// It only presents - what each control does is decided by the screen above
/// and arrives in [params] as callbacks, so this stays a plain description of
/// the call and can be put on a test screen on its own. This widget owns the
/// toolbar and selects the body arrangement through
/// [OrientationLayoutSelector]: [CallControlsPortrait] or
/// [CallControlsLandscape].
class CallControls extends StatelessWidget {
  const CallControls({super.key, required this.callStatus, required this.popupMenuItems, required this.params});

  final CallStatus callStatus;

  /// The options offered in the toolbar menu; they belong to the screen, which
  /// owns how the video is fitted and what is behind it, and decides which
  /// apply. The menu is there only while it has an item: the picture's options
  /// while the far end's video is, the screen share where a call can share.
  final List<PopupMenuEntry<void>> popupMenuItems;

  final CallScreenParams params;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).extension<CallScreenStyles>()?.primary;

    final activeCalls = params.activeCalls;

    return Column(
      children: [
        AppBar(
          leading: style?.appBar?.showBackButton == false ? null : const ExtBackButton(),
          backgroundColor: style?.appBar?.backgroundColor,
          foregroundColor: style?.appBar?.foregroundColor,
          primary: style?.appBar?.primary ?? false,
          // Global status line: signaling state, media
          // failure or the worst stream quality across calls.
          centerTitle: true,
          title: CallToolbarStatus(
            callStatus: callStatus,
            networkQuality: activeCalls.worstNetworkQuality,
            iceConnectionIssue: activeCalls.firstIceConnectionIssue,
            voiceNoiseReductionFailed: params.voiceNoiseReductionFailed,
            style: style?.callInfo,
          ),
          actions: [
            if (params.crmButton case final crm? when params.onCrmOpened != null)
              CallCrmButton(config: crm, onPressed: params.onCrmOpened!),
            if (popupMenuItems.isNotEmpty)
              _optionsMarkedFor(
                params.roomScreenShare,
                SemanticAction.button(
                  label: context.l10n.call_settings_additional_options,
                  identifier: callActionsOptionsId,
                  child: CallPopupMenuButton<void>(items: popupMenuItems, child: const Icon(Icons.more_vert)),
                ),
              ),
          ],
        ),
        Expanded(
          child: OrientationLayoutSelector(
            portrait: CallControlsPortrait(params: params),
            landscape: CallControlsLandscape(params: params),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

/// The options menu, marked while the host shares to his room: the menu holds the share's Stop.
/// The mark goes around the merged control, not inside it: a node of its own inside would take the
/// control's id and bounds with it.
Widget _optionsMarkedFor(ScreenShareStatus? roomScreenShare, Widget options) =>
    roomScreenShare == null ? options : ScreenShareMark(identifier: callActionsScreenShareBadgeId, child: options);
