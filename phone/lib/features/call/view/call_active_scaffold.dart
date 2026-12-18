import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/blocs/blocs.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../call.dart';

class CallActiveScaffold extends StatefulWidget {
  const CallActiveScaffold({
    super.key,
    required this.callStatus,
    required this.activeCalls,
    required this.focusedCall,
    required this.audioDevice,
    required this.availableAudioDevices,
    required this.callConfig,
    required this.canMerge,
    required this.canAdd,
    required this.canStartAttendedTransfer,
    required this.conference,
    this.invitedVideo,
    required this.conferenceParked,
    required this.localPlaceholderBuilder,
    required this.remotePlaceholderBuilder,
    required this.keepControlsVisible,
    this.contactResolver,
    this.linkedCall,
    this.handOver,
    this.addParticipantAvailability = AddParticipantAvailability.hidden,
    this.voiceNoiseReductionFailed = false,
    this.canShareScreen = false,
    this.screenShare,
    this.roomScreenShare,
    this.screenShareHoldsCamera = false,
    this.crmButton,
    this.inConferenceWithoutVideo = false,
    this.screenShareSupported = false,
  });

  final CallStatus callStatus;

  final List<ActiveCall> activeCalls;

  /// The call the info block and the action area act on (see
  /// [CallState.focusedCall]); the call list highlights its row.
  final ActiveCall focusedCall;
  final CallAudioDevice? audioDevice;
  final List<CallAudioDevice> availableAudioDevices;
  final CallCapabilitiesConfig callConfig;

  /// Whether the calls at hand can be merged into a conference right now (see
  /// [CallState.canMerge]). The Merge control is shown disabled when they
  /// cannot, and absent where the deployment offers no conferences at all.
  final bool canMerge;

  /// Whether a call standing outside the room can be brought into it now (see
  /// [CallState.canAdd]).
  final bool canAdd;

  /// Whether an attended transfer can be started for the focused call (see
  /// [CallState.canLinkCallTo]). Gated here rather than by a looser rule in
  /// the widget, so the person is not sent to the lists for a transfer the
  /// bloc will then refuse.
  final bool canStartAttendedTransfer;

  /// The call placed on behalf of another one, while one is being placed
  /// (see [CallState.linkedCall]): the consultation an attended transfer
  /// hands the call it is for over to.
  final LinkedCall? linkedCall;

  /// The hand-over the transfer menu offers (see [CallState.handOverFor]),
  /// or null when there is none.
  final HandOver? handOver;

  /// Whether somebody can be called into the conversation on the screen
  /// (see [CallState.addParticipantAvailability]).
  final AddParticipantAvailability addParticipantAvailability;

  /// Whether the voice noise reduction asked for did not start on the open microphone.
  final bool voiceNoiseReductionFailed;

  /// Whether the focused call can show the phone's screen now ([CallState.canShareScreen], which
  /// also says whether this phone can share at all); the menu offers to start a share only then,
  /// and to stop one whenever it runs.
  final bool canShareScreen;

  /// Where the share the focused call shows stands ([CallState.screenShareOf]): the call's own,
  /// or for a leg of the room the room's.
  final ScreenShareStatus? screenShare;

  /// Where the host's share to his room stands ([CallState.roomScreenShare]).
  final ScreenShareStatus? roomScreenShare;

  /// Whether a share holds the focused call's own video sender ([CallScreenParams.screenShareHoldsCamera]).
  final bool screenShareHoldsCamera;

  /// Whether the far end put the focused call into a conference without video
  /// ([CallScreenParams.inConferenceWithoutVideo]).
  final bool inConferenceWithoutVideo;

  /// Whether this phone can show its screen in a call at all ([CallState.screenShareSupported]).
  final bool screenShareSupported;

  /// Whether the room has stood aside for a call outside it
  /// ([CallState.conferenceMustPark]).
  final bool conferenceParked;

  /// The conference room, when this session hosts one: the panel renders it
  /// and the control grid acts on it instead of on the focused leg.
  final ConferenceState conference;

  /// The video of somebody else's room this client was invited to, when it
  /// was: the camera control of the call it came through is the room's.
  final InvitedConferenceVideo? invitedVideo;

  final WidgetBuilder? localPlaceholderBuilder;
  final WidgetBuilder? remotePlaceholderBuilder;

  /// Whether the call controls have to stay on screen: it stops both the idle
  /// timer and the tap that hides them from taking them away. Why they have to
  /// is decided by the caller.
  final bool keepControlsVisible;

  /// Resolves the remote number to a contact so the avatar shown in place of the
  /// video can use the contact photo; without it the avatar falls back to initials.
  final ContactResolver? contactResolver;

  /// The CRM button the deployment configured; null where it has none. Whether
  /// it is offered for the call on the screen is decided here.
  final CrmButtonConfig? crmButton;

  @override
  CallActiveScaffoldState createState() => CallActiveScaffoldState();
}

class CallActiveScaffoldState extends State<CallActiveScaffold> {
  /// Cached `CallBloc` obtained in `initState`.
  /// Avoids unsafe `context.read` during widget deactivation (e.g., navigation pop).
  late final CallBloc _callBloc;

  /// Manages the visibility state of call controls (Compact vs. Expanded) and
  /// handles the auto-hide timer logic based on user activity and call state.
  late final CompactAutoResetController _compactController;

  /// Controls the object fit mode (cover or contain) for the remote video stream.
  ///
  /// Consider moving this to a global state (e.g., BLoC or Some config provider).
  RTCVideoViewObjectFit _videoFit = RTCVideoViewObjectFit.RTCVideoViewObjectFitCover;

  /// Controls the visual style of the background when the video does not fill the screen.
  ///
  /// Consider moving this to a global state (e.g., BLoC or Some config provider).
  VideoBackgroundMode _backgroundMode = VideoBackgroundMode.blur;

  /// Whether the in-call keypad is open. Owned here rather than inside the
  /// actions grid: the layout around the open keypad changes too (the avatar
  /// hides), so a single owner keeps both in sync.
  bool _inCallKeypadShown = false;

  /// The digits typed on the open keypad. Owned with the keypad flag so both
  /// empty out together. A notifier rather than plain state: only the digit
  /// displays listen, so a keypress repaints them alone instead of rebuilding
  /// the whole call screen (and re-wiring the native video renderer with it).
  final _dtmfInput = ValueNotifier<String>('');

  /// Looks at the remote video of the current call and says whether it shows
  /// a picture; it follows the call handed to it in [didUpdateWidget].
  late final RemoteFrameProbe _remoteFrameProbe;

  static const Duration _debounceDuration = Duration(seconds: 2);
  DateTime? _debounceReleaseTime;
  Timer? _debounceTimer;
  StreamSubscription? _debounceByStateSubscription;

  @override
  void initState() {
    super.initState();
    // Cache the CallBloc reference to avoid context lookups in callbacks.
    _callBloc = context.read<CallBloc>();

    // The probe comes first: the controller's initial state reads it.
    _remoteFrameProbe = RemoteFrameProbe()
      ..stream = widget.activeCalls.current.remoteStream
      ..addListener(_onRemoteFrameChanged);
    _compactController = CompactAutoResetController(initiallyActive: _autoHide);
    _remoteFrameProbe.start();

    // Dispatch interaction debounce whenever any call is in updating state
    // to prevent user race conditions e.g hold or upgrade to video when the call is updating from remote side.
    _debounceByStateSubscription = _callBloc.stream.listen((state) {
      if (state.activeCalls.any((call) => call.updating)) {
        dispatchInteractionDebounce();
      }
    });
  }

  @override
  void didUpdateWidget(covariant CallActiveScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The probe follows the current call; a new stream forgets the picture of
    // the old one before the controls below decide anything on it.
    _remoteFrameProbe.stream = widget.activeCalls.current.remoteStream;
    // The far side says its picture is back after it sent none (it held the
    // call, or handed it over to somebody else): the frames it sent before say
    // nothing of what comes now, and until one comes the avatar stays.
    final (was, now) = (oldWidget.activeCalls.current, widget.activeCalls.current);
    if (was.callId == now.callId && was.remoteCameraEnabled == false && now.remoteCameraEnabled != false) {
      _remoteFrameProbe.forget();
    }
    // Covers a change of the call itself, of its picture just above, and of
    // the demand to keep the controls, which arrives as a new value from above.
    _syncAutoHide(reason: 'didUpdateWidget');
    // A DTMF session belongs to the call it was opened for: when the focus
    // moves - a tap on another row, a ringing call grabbing it, the focused
    // call ending - the keypad closes and its digits go with it. Without this
    // the open-keypad flag outlives its call and the keypad springs open on
    // one the user never opened it for. (A rebuild follows this callback, so
    // no setState is needed.)
    if (oldWidget.focusedCall.callId != widget.focusedCall.callId) {
      _inCallKeypadShown = false;
      _dtmfInput.value = '';
    }
  }

  /// Whether the video of the current call is kept off the screen: while it
  /// is held (the picture would freeze on its last frame - and when both sides
  /// hold and one resumes, the other would see video start while still held)
  /// and while another call is focused (the controls describe that one, and a
  /// live picture of somebody else behind them would put two people on screen
  /// at once), and while the far end says it sends no picture: a line that
  /// stopped sending - a screen share ended where no camera follows - would
  /// freeze on its last frame.
  bool get _remoteVideoHidden {
    final activeCall = widget.activeCalls.current;
    // In a room every participant's picture is in the room's own rows and
    // tiles; one leg's call video behind them would single that one out.
    return activeCall.held ||
        activeCall.remoteCameraEnabled == false ||
        widget.focusedCall.callId != activeCall.callId ||
        widget.conference.isLeg(activeCall.callId) ||
        _invitedRoom != null;
  }

  /// The room somebody else holds, while the screen is about it
  /// (CallScreenParams.invitedRoom): its participants' pictures are in its
  /// rows and tiles, as a host's are, and the call's own video is not what the
  /// participant looks at - a host on the web sends his camera to the room
  /// only.
  /// The share that goes to the room the screen is about: the host's to his
  /// own, or this client's to the room it was invited to - its controls mark
  /// it and stop it the same way.
  ScreenShareStatus? get _roomShare => widget.roomScreenShare ?? (_invitedRoom == null ? null : widget.screenShare);

  InvitedConferenceVideo? get _invitedRoom => InvitedConferenceVideo.roomOf(
    widget.invitedVideo,
    hosts: widget.conference.isPresent,
    focusedLine: widget.focusedCall.line,
  );

  /// Whether the picture of the other person is on the screen right now - the
  /// far side sends frames with something in them, and nothing keeps them off.
  /// Decided once, here: it tells the controls whether to show an avatar
  /// instead, and whether they may hide at all.
  bool get _remotePictureShown => _remoteFrameProbe.renderable && !_remoteVideoHidden;

  /// Whether the controls may hide themselves as things stand: only over a
  /// picture worth uncovering, and only while nothing demands they stay. Off
  /// a picture - an audio call, a ringing one, a far side sending black -
  /// hiding them would leave the screen empty, with no hint of how to get
  /// them back.
  bool get _autoHide =>
      !_pageOpen &&
      _remotePictureShown &&
      widget.activeCalls.shouldAutoHideControls(keepControlsVisible: widget.keepControlsVisible);

  /// The phone's arrangement, which opens the room in full screen and closes
  /// it when it stops applying.
  final _handset = GlobalKey<CallScreenHandsetState>();

  void _openConferenceFullScreen() {
    _handset.currentState?.openConferenceFullScreen();
    _compactController.setCompact(false, reason: 'conference full screen');
  }

  /// Whether a page is over the call - a watch's page or keypad, the CRM page
  /// on a phone: it is being read, so the controls neither hide on their own
  /// nor on a tap.
  bool _pageOpen = false;

  void _onPageOpenChanged(bool open) {
    if (!mounted || open == _pageOpen) return;
    _pageOpen = open;
    _syncAutoHide(reason: open ? 'a page is open over the call' : 'the page over the call closed');
    if (open) _compactController.setCompact(false, reason: 'a page is open over the call');
  }

  /// Turns the auto-hide of the call controls on or off.
  void _syncAutoHide({required String reason}) {
    _compactController.setActive(_autoHide, reason: reason);
    // Controls that must stay visible and are already hidden have to come back:
    // the controller expands on its own only when the auto-hide changes state.
    if (widget.keepControlsVisible) _compactController.setCompact(false, reason: reason);
  }

  /// Shows or hides the call controls on a tap anywhere on the call screen -
  /// the picture, the bare toolbar, the space around the controls - or only
  /// ever shows them while they are required to stay. Where the auto-hide is
  /// off, the controller refuses to hide and the tap changes nothing: no
  /// video check is needed here, and none belongs here.
  void _toggleControls() {
    if (widget.keepControlsVisible || _pageOpen) {
      _compactController.setCompact(false, reason: 'the controls are required to stay');
    } else {
      _compactController.toggle();
    }
  }

  @override
  void dispose() {
    _remoteFrameProbe.removeListener(_onRemoteFrameChanged);
    _remoteFrameProbe.dispose();
    _compactController.dispose();
    _debounceByStateSubscription?.cancel();
    _dtmfInput.dispose();
    super.dispose();
  }

  /// The picture arriving or going away changes whether the controls may
  /// hide, the same way a change of the call does - and what is drawn behind
  /// them. (The probe may also fire from inside [didUpdateWidget], where a
  /// rebuild is already on its way; the extra setState is harmless there.)
  void _onRemoteFrameChanged() {
    _syncAutoHide(reason: 'remote frame');
    if (mounted) setState(() {});
  }

  // --- Focused-call intent helpers -----------------------------------------
  // AGENTS.md: callbacks in the widget tree are single-expression; multi-step
  // logic lives here.

  /// Holds the focused call, or resumes it (holding the other live calls
  /// first) when it is already held.
  void _setFocusedHeld(bool value) {
    _callBloc.add(
      value
          ? CallControlEvent.setHeld(widget.focusedCall.callId, true)
          : CallControlEvent.resumedHoldingOthers(widget.focusedCall.callId),
    );
    dispatchInteractionDebounce();
  }

  /// Hands [referrerCall] over to [replacedCall]. Both come from the transfer
  /// menu, which picks the second call by one rule rather than guessing it
  /// from which call is live: a third call answered meanwhile would be the
  /// live one, and handing the referrer to it would connect two people who
  /// never meant to talk.
  void _submitAttendedTransfer(ActiveCall referrerCall, ActiveCall replacedCall) {
    _callBloc.add(CallControlEvent.attendedTransferSubmitted(referrerCall: referrerCall, replacedCall: replacedCall));
  }

  /// Sends the person to the lists to choose whom to consult before handing
  /// the focused call over. Refused where somebody is already choosing for
  /// something that outranks it; then the person stays on the call.
  void _startAttendedTransfer() {
    final l10n = context.l10n;
    final asked = context.read<DestinationPickingCubit>().ask(
      AttendedTransferPurpose(
        announcement: l10n.main_Text_attendedTransferInitiated,
        pickLabel: l10n.contact_SemanticsLabel_attendedTransfer,
        controller: CallControllerScope.of(context),
        anchorCallId: widget.focusedCall.callId,
      ),
    );
    if (asked) _callBloc.add(const CallControlEvent.linkedCallPickingStarted());
  }

  void _setFocusedCamera(bool value) {
    _callBloc.add(CallControlEvent.cameraEnabled(widget.focusedCall.callId, value));
    dispatchInteractionDebounce();
  }

  /// Handles a camera-button tap when the call was downgraded to audio-only
  /// because camera permission was denied. Re-checks the live permission so a
  /// mid-call grant is honoured: if granted, enables the camera; otherwise
  /// opens app settings.
  Future<void> _onCameraPermissionDeniedPressed() async {
    final appPermissions = context.read<AppPermissions>();
    final granted = await appPermissions.isPermissionGranted(Permission.camera);
    if (!mounted) return;
    if (granted) {
      _setFocusedCamera(true);
    } else {
      await appPermissions.toAppSettings();
    }
  }

  /// Opens or closes the in-call keypad; closing drops the collected digits.
  void _setKeypadShown(bool shown) {
    setState(() => _inCallKeypadShown = shown);
    if (!shown) _dtmfInput.value = '';
  }

  /// Sends the pressed key as DTMF and appends it to the shown digits. No
  /// setState: the buffer is a notifier and only its displays repaint.
  void _sendDtmfKey(String value) {
    _callBloc.add(CallControlEvent.sentDTMF(widget.focusedCall.callId, value));
    _dtmfInput.value += value;
  }

  void _hangupFocused() {
    // The grid acts on the room whenever the focused call is a leg - its
    // microphone does, its hold does - and so does the hangup: a room is not
    // ended by picking one of its participants. Dropping a single
    // participant is the panel's own control, on that participant's row.
    if (widget.conference.isLeg(widget.focusedCall.callId)) {
      _callBloc.add(const CallControlEvent.conferenceEnded(endedBy: CallkeepEndedBy.user));
    } else {
      _callBloc.add(CallControlEvent.ended(widget.focusedCall.callId, endedBy: CallkeepEndedBy.user));
    }
    dispatchInteractionDebounce();
  }

  /// Answers the focused ringing call with the single intent that holds the
  /// answered others / ends the non-holdable ones (see
  /// [CallControlEvent.answerFocused]).
  void _answerFocused() {
    final activeCalls = widget.activeCalls;
    final others = activeCalls.nonIncomingRinging;
    _callBloc.add(
      CallControlEvent.answerFocused(
        widget.focusedCall.callId,
        hasHoldableOthers: others.any((call) => call.wasAccepted),
        hasNonRingingOthers: others.isNotEmpty,
      ),
    );
    dispatchInteractionDebounce();
  }

  @override
  Widget build(BuildContext context) {
    // The media overlay follows the derived `current` call; the controls below
    // act on the focused one and take what they need for themselves.
    final activeCall = widget.activeCalls.current;

    final style = Theme.of(context).extension<CallScreenStyles>()?.primary;

    // One set of values for whichever arrangement shows them.
    final controlsParams = CallScreenParams(
      voiceNoiseReductionFailed: widget.voiceNoiseReductionFailed,
      activeCalls: widget.activeCalls,
      focusedCall: widget.focusedCall,
      audioDevice: widget.audioDevice,
      availableAudioDevices: widget.availableAudioDevices,
      callConfig: widget.callConfig,
      contactResolver: widget.contactResolver,
      keypadShown: _inCallKeypadShown,
      dtmfInput: _dtmfInput,
      // Blocks everything that talks to the server: while a
      // previous action is still settling, while signaling is
      // not ready, while a call is being renegotiated, and while
      // a pulled call waits for the server's re-INVITEs after the
      // pull to settle.
      interactionsEnabled:
          interactionsDebounceActive == false &&
          widget.callStatus == CallStatus.ready &&
          widget.activeCalls.any((call) => call.updating || call.pullSettling) == false,
      remotePictureShown: _remotePictureShown,
      onCallSelected: (callId) => _callBloc.add(CallControlEvent.callSelected(callId)),
      onKeypadToggle: _setKeypadShown,
      onCameraChanged: _setFocusedCamera,
      onCameraPermissionDeniedPressed: _onCameraPermissionDeniedPressed,
      onMutedChanged: (value) => _callBloc.add(CallControlEvent.setMuted(widget.focusedCall.callId, value)),
      onAudioDeviceChanged: (device) =>
          _callBloc.add(CallControlEvent.audioDeviceSet(widget.focusedCall.callId, device)),
      onBlindTransferInitiated: () => _callBloc.add(CallControlEvent.blindTransferInitiated(widget.focusedCall.callId)),
      onAttendedTransferInitiated: _startAttendedTransfer,
      onAttendedTransferSubmitted: _submitAttendedTransfer,
      linkedCall: widget.linkedCall,
      handOver: widget.handOver,
      canStartAttendedTransfer: widget.canStartAttendedTransfer,
      onHeldChanged: _setFocusedHeld,
      onKeyPressed: _sendDtmfKey,
      onHangup: _hangupFocused,
      onAccept: _answerFocused,
      onMerge: widget.canMerge ? _mergeCalls : null,
      onConferenceAdd: widget.canAdd ? _addToConference : null,
      conference: widget.conference,
      invitedVideo: widget.invitedVideo,
      conferenceParked: widget.conferenceParked,
      onConversationSwitched: (callId) => _callBloc.add(CallControlEvent.conversationSwitched(callId)),
      onConferenceSelfMuted: (muted) => _callBloc.add(CallControlEvent.conferenceSelfMuted(muted)),
      onConferenceParticipantMuted: (callId, muted) =>
          _callBloc.add(CallControlEvent.conferenceParticipantMuted(callId, muted)),
      onConferenceParticipantHangup: (callId) =>
          _callBloc.add(CallControlEvent.ended(callId, endedBy: CallkeepEndedBy.user)),
      onConferenceCameraChanged: (enabled) => _callBloc.add(CallControlEvent.conferenceCameraEnabled(enabled)),
      onConferenceCameraSwitched: () => _callBloc.add(const CallControlEvent.conferenceCameraSwitched()),
      // The focused call is a leg wherever the room's screens show it: the bloc takes a leg's share
      // for the room's.
      roomScreenShare: _roomShare,
      screenShareHoldsCamera: widget.screenShareHoldsCamera,
      inConferenceWithoutVideo: widget.inConferenceWithoutVideo,
      onConferenceScreenShare: widget.canShareScreen || _roomShare != null
          ? (share) => _callBloc.add(
              share
                  ? CallControlEvent.screenShareStarted(widget.focusedCall.callId)
                  : CallControlEvent.screenShareStopped(widget.focusedCall.callId),
            )
          : null,
      openConferenceFullScreen: _openConferenceFullScreen,
      addParticipantAvailability: widget.addParticipantAvailability,
      onAddParticipant: _addParticipant,
      onAddParticipantCancelled: _cancelAddParticipant,
      crmButton: _offeredCrmButton,
      onCrmOpened: _openCrmPage,
    );

    // The arrangements differ only in the controls; the picture, the gesture
    // and the hiding around them, and the state they run on, are the same.
    return AdaptiveLayout(
      handset: (_) => _frame(
        activeCall: activeCall,
        style: style,
        controls: CallScreenHandset(
          key: _handset,
          compact: _compactController,
          callStatus: widget.callStatus,
          popupMenuItems: _popupMenuItems,
          params: controlsParams,
          onPageOpenChanged: _onPageOpenChanged,
        ),
      ),
      watch: (_) => _frame(
        activeCall: activeCall,
        style: style,
        controls: CallScreenWatch(
          onPageOpenChanged: _onPageOpenChanged,
          callStatus: widget.callStatus,
          params: controlsParams,
          video: _watchVideoOptions,
        ),
      ),
    );
  }

  /// The call screen around its [controls]: the remote picture under them,
  /// the gesture that shows and hides them and the layer that does it.
  Widget _frame({required ActiveCall activeCall, required CallScreenStyle? style, required Widget controls}) {
    // One gesture owns showing and hiding the controls, and it wraps the whole
    // screen rather than sitting inside it: a layer under the controls would
    // never see a tap on the toolbar, which paints over it and swallows it.
    // The controls themselves keep their own taps - a child that handles a tap
    // wins it before this one does.
    //
    // It says nothing to assistive technology: a stop the size of the screen
    // wrapped around every control would be announced before all of them. The
    // same gesture is offered separately below, as a node of its own.
    return GestureDetector(
      onTap: _toggleControls,
      excludeFromSemantics: true,
      child: ThemedScaffold(
        background: style?.background,
        extendBodyBehindAppBar: true,
        // The orientation itself is read where it is used, from the ambient
        // data; this builder is here to rebuild the layers when it changes.
        body: OrientationBuilder(
          builder: (context, _) {
            return Stack(
              children: [
                if (_remoteFrameProbe.renderable)
                  RemoteVideoViewOverlay(
                    remoteStream: activeCall.remoteStream,
                    videoFit: _videoFit,
                    remotePlaceholderBuilder: widget.remotePlaceholderBuilder,
                    backgroundMode: _backgroundMode,
                    hideVideo: _remoteVideoHidden,
                  ),
                // The same gesture for anyone navigating by name rather than
                // by sight, as a node with a name of its own. It is offered
                // only while it changes something: with the controls pinned,
                // or with no picture to uncover, there is nothing to put away,
                // and announcing an action that does nothing is worse than
                // announcing none.
                if (_autoHide)
                  AnimatedBuilder(
                    animation: _compactController,
                    builder: (context, _) => Positioned.fill(
                      child: Semantics(
                        // A node of its own, not an annotation merged into
                        // whatever sits above: without this the label and the
                        // id land on an ancestor, and on a device that
                        // ancestor is not exposed at all.
                        container: true,
                        button: true,
                        identifier: callControlsToggleId,
                        label: _compactController.compact
                            ? context.l10n.call_SemanticsLabel_showControls
                            : context.l10n.call_SemanticsLabel_hideControls,
                        onTap: _toggleControls,
                        // Nothing below may form a node of its own: the name,
                        // the id and the action have to stay on this one. The
                        // child is empty today, and this keeps it that way for
                        // whoever puts something in it later.
                        excludeSemantics: true,
                        // Draws nothing and takes no touches: the gesture above
                        // already covers the screen for anyone tapping it.
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                // The controls are handed to the builder rather than built
                // inside it: showing and hiding them is a property of the layer
                // around them, and there is no reason to rebuild the controls
                // themselves every time it flips.
                // Keyed: the toggle above comes and goes with whether the
                // controls may hide, and without a key this layer would be
                // matched to its place instead - and the controls, their
                // routes and an open menu built anew.
                AnimatedBuilder(
                  key: const ValueKey('callControlsLayer'),
                  animation: _compactController,
                  // No inset here: each host of the controls keeps its own
                  // routes off the system's areas (CallScreenHandset,
                  // CallScreenWatch), so a menu in them covers the screen.
                  builder: (context, child) =>
                      HideableLayer(hidden: _compactController.compact, padding: EdgeInsets.zero, child: child!),
                  child: controls,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The picture and camera choices a watch face offers under More, which
  /// the phone keeps in its toolbar menu and its preview.
  CallWatchVideoOptions get _watchVideoOptions {
    final activeCall = widget.activeCalls.current;
    return CallWatchVideoOptions(
      fit: _videoFit,
      onFitToggled: _onVideoFitTogglePressed,
      backgroundMode: _backgroundMode,
      onBackgroundToggled: _onBackgroundModeToggled,
      // The phone switches the camera on its preview, which a face has no
      // room for.
      onCameraSwitched: activeCall.isCameraActive && activeCall.frontCamera != null ? _switchCamera : null,
    );
  }

  void _switchCamera() => _callBloc.add(CallControlEvent.cameraSwitched(widget.activeCalls.current.callId));

  /// Merges every call that can join a room. The set is read at the moment
  /// the button is pressed rather than captured with the callback: a call may
  /// have ended or been answered since the frame was built.
  void _mergeCalls() => _callBloc.add(CallControlEvent.merged(_callBloc.state.mergeableCallIds));

  /// Brings every call that can join the standing room into it, one request
  /// per call as the protocol takes them. The set is read at the moment the
  /// button is pressed, and while a room is up it is exactly the calls
  /// outside it that can join.
  void _addToConference() {
    for (final callId in _callBloc.state.mergeableCallIds) {
      _callBloc.add(CallControlEvent.callAddedToRoom(callId));
    }
  }

  /// Sends the person to the lists to choose who to call into the
  /// conversation on the screen: the focused call, or the room when it is one
  /// of its legs. What it is for is read at the moment of the press, as for a
  /// merge: the focus may have moved since the frame was built.
  ///
  /// Refused where somebody is already choosing for something that outranks
  /// it; then the person stays on the call.
  void _addParticipant() {
    final anchorCallId = _callBloc.state.focusedCall?.callId;
    if (anchorCallId == null) return;
    final l10n = context.l10n;
    final asked = context.read<DestinationPickingCubit>().ask(
      AddParticipantPurpose(
        announcement: l10n.main_Text_addParticipantInitiated,
        pickLabel: l10n.contact_SemanticsLabel_addParticipant,
        controller: CallControllerScope.of(context),
        anchorCallId: anchorCallId,
        intoRoom: _callBloc.state.isLeg(anchorCallId),
      ),
    );
    if (asked) _callBloc.add(const CallControlEvent.linkedCallPickingStarted());
  }

  /// Gives up on the call placed to join while it rings: ending it is what
  /// gives the conversation back (see [CallState.linkedCall]).
  void _cancelAddParticipant() {
    final linked = widget.linkedCall;
    if (linked == null || linked.purpose != LinkedCallPurpose.join) return;
    _callBloc.add(CallControlEvent.ended(linked.callId, endedBy: CallkeepEndedBy.user));
  }

  /// The CRM button for the focused call, or null where it is not offered.
  ///
  /// Not while an incoming call rings: the screen is then about answering it,
  /// and a page over it would hide the accept and decline buttons. An outgoing
  /// call has it from the start, so the record can be read while it rings.
  /// And only for a number long enough to be a customer's ([CrmButtonConfig.appliesTo]).
  CrmButtonConfig? get _offeredCrmButton {
    final crm = widget.crmButton;
    final call = widget.focusedCall;
    if (crm == null || call.isIncomingRinging || call.wasHungUp) return null;
    return crm.appliesTo(call.handle.value) ? crm : null;
  }

  /// Opens the CRM page for the focused call on top of the call screen's own
  /// pages (CallScreenHandset.openCrmPage): back or the close button return
  /// to the call, which goes on meanwhile, and the page goes when the focus
  /// leaves the call, a call rings or the call screen closes. The number and
  /// the direction are read at the moment of the press, as the focus may have
  /// moved since the frame was built.
  void _openCrmPage() {
    final crm = _offeredCrmButton;
    if (crm == null) return;
    final call = widget.focusedCall;
    final page = crm.pageFor(
      number: call.handle.value,
      direction: call.isIncoming ? CrmCallDirection.inbound : CrmCallDirection.outbound,
    );
    _handset.currentState?.openCrmPage(call.callId, page);
  }

  /// Generates the list of menu items for the call options popup; the toolbar
  /// shows the menu only when the list has something in it.
  ///
  /// The picture's items - the video fit toggle, and the background mode toggle
  /// in 'contain' mode only, as the background is not visible in 'cover' mode -
  /// are there while the far end's video is ([ActiveCallListAutoCompact.shouldAutoCompact]).
  /// The screen share item follows them where the call can share
  /// ([canShareScreen]), in audio calls too: there it is the menu's one item.
  List<PopupMenuEntry<void>> get _popupMenuItems {
    final iconColor = Theme.of(context).colorScheme.onSurface;
    final screenShare = _screenShareMenuItem(iconColor);

    return [
      if (widget.activeCalls.shouldAutoCompact) ...[
        CallPopupMenuItem(
          onTap: _onVideoFitTogglePressed,
          text: _videoFit.actionLabelL10n(context),
          icon: Icon(_videoFit.actionIcon, color: iconColor),
        ),
        if (_videoFit.isContain)
          CallPopupMenuItem(
            onTap: _onBackgroundModeToggled,
            text: _backgroundMode.actionLabelL10n(context),
            icon: Icon(_backgroundMode.actionIcon, color: iconColor),
          ),
      ],
      ?screenShare,
    ];
  }

  /// Starts showing the phone's screen in the focused call, or stops it while it is shown; `null`
  /// where there is nothing to offer: a phone that cannot share, or a call that cannot (held, not
  /// answered) - both are [canShareScreen]. A call in a conference without video gets the entry
  /// disabled, with the reason as its text. For a leg of the room the share is the room's.
  CallPopupMenuItem<void>? _screenShareMenuItem(Color iconColor) {
    final callId = widget.focusedCall.callId;
    if (widget.screenShare != null) {
      // In the accent, as the full screen's: what stops the screen the others see.
      final accent = Theme.of(context).colorScheme.primary;
      return CallPopupMenuItem(
        identifier: callActionsScreenShareId,
        onTap: () => _callBloc.add(CallControlEvent.screenShareStopped(callId)),
        text: context.l10n.call_screenShare_actionLabel_stop,
        icon: Icon(Icons.stop_screen_share_outlined, color: accent),
        accent: accent,
      );
    }
    // Offered where a share could start but the call's video would reach nobody: in place, disabled,
    // saying why.
    if (widget.inConferenceWithoutVideo && widget.screenShareSupported) {
      return CallPopupMenuItem(
        identifier: callActionsScreenShareId,
        enabled: false,
        text: context.l10n.call_conferenceWithoutVideo_hint,
        icon: Icon(Icons.screen_share_outlined, color: iconColor.withValues(alpha: 0.38)),
      );
    }
    if (!widget.canShareScreen) return null;
    return CallPopupMenuItem(
      identifier: callActionsScreenShareId,
      onTap: () => _callBloc.add(CallControlEvent.screenShareStarted(callId)),
      text: context.l10n.call_screenShare_actionLabel_share,
      icon: Icon(Icons.screen_share_outlined, color: iconColor),
    );
  }

  void _onVideoFitTogglePressed() {
    setState(() => _videoFit = _videoFit.toggled);
  }

  void _onBackgroundModeToggled() {
    setState(() => _backgroundMode = _backgroundMode.toggled);
  }

  bool get interactionsDebounceActive {
    if (_debounceReleaseTime == null) return false;
    return DateTime.now().isBefore(_debounceReleaseTime!);
  }

  void dispatchInteractionDebounce({Duration? duration}) {
    _debounceReleaseTime = DateTime.now().add(duration ?? _debounceDuration);
    _debounceTimer?.cancel();
    _debounceTimer = Timer(duration ?? _debounceDuration, () {
      if (mounted) setState(() {});
    });
  }
}
