import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Notification;

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:clock/clock.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:async/async.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';
import 'package:webtrit_phone/mappers/signaling/signaling.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:signaling_service/signaling_service.dart';

import '../conference/conference.dart';
import '../extensions/extensions.dart';
import '../models/models.dart';
import '../services/services.dart';
import '../utils/utils.dart';
import 'screen_share_coordinator.dart';

export 'package:webtrit_callkeep/webtrit_callkeep.dart' show CallkeepHandle, CallkeepHandleType;

export 'screen_share_coordinator.dart';

part 'call_bloc.freezed.dart';

part 'call_conference_event_mapping.dart';

part 'call_event.dart';

part 'call_handshake_action_mapping.dart';

part 'call_signaling_event_mapping.dart';

part 'call_state.dart';

const int _kUndefinedLine = -1;

final _logger = Logger('CallBloc');

/// A callback function type for handling diagnostic reports for call request errors.
/// It takes the [callId] of the failed call and the specific [CallkeepCallRequestError]
/// as parameters, allowing for detailed error logging or reporting.
typedef OnDiagnosticReportRequested = void Function(String callId, CallkeepCallRequestError error);

/// Called for an ICE failure that has a [finding], with what the event that
/// counts it says about the call.
typedef OnIceFailureFound = void Function(IceFailureFinding finding, Map<String, Object> parameters);

/// Resolves the final SIP `from` number for an outgoing call.
///
/// [callerProvidedFromNumber] is whatever the UI passed via
/// [CallControlEvent.started] (a guest-line number, the user's main number,
/// or `null`). [destination] is the dialed number (used for caller-ID matcher
/// lookup when [callerProvidedFromNumber] is null).
///
/// The closure owns the full policy: main-number normalisation,
/// matcher-based fallback, default fallback. Composition root supplies it
/// (see `main_shell.dart`); the bloc only knows the shape.
typedef OutgoingFromNumberResolver = String? Function(String? callerProvidedFromNumber, String destination);

const _getUserMediaPushKitTimeout = Duration(seconds: 8);

class CallBloc extends Bloc<CallEvent, CallState> implements CallkeepDelegate {
  final CallLogsRepository callLogsRepository;
  final void Function(String callId, String callerName) _onMissedCall;
  final LinesStateRepository linesStateRepository;
  final PresenceInfoRepository presenceInfoRepository;
  final DialogInfoRepository dialogInfoRepository;
  final PresenceSettingsRepository presenceSettingsRepository;
  final QueuedTerminationRequestsRepository queuedTerminationRequestsRepository;
  final OutgoingFromNumberResolver resolveOutgoingFromNumber;
  final Function(Notification) submitNotification;

  /// Resolves the current camera permission state. Used to confirm that an
  /// audio-only downgrade on an incoming video call was caused by a denied
  /// camera permission (rather than a hardware failure) before steering the
  /// user toward app settings. When [null], no downgrade hint is raised.
  final Future<bool> Function()? isCameraPermissionGranted;

  /// Callback invoked when the signaling client reports a critical session
  /// error (e.g. [SignalingDisconnectCode.sessionMissedError]). The
  /// composition root owns the resolution of the logout reason and the
  /// logout dispatch (see `SessionInvalidationHandler`), so the bloc only
  /// reports.
  final Future<void> Function() onSessionMissedReported;

  final Callkeep callkeep;
  late final CallMediaManager _mediaManager;

  final SDPMunger? sdpMunger;
  final SdpSanitizer? sdpSanitizer;
  final WebrtcOptionsBuilder? webRtcOptionsBuilder;
  final IceFilter? iceFilter;
  final UserMediaBuilder userMediaBuilder;
  final PeerConnectionPolicyApplier? peerConnectionPolicyApplier;
  final ContactResolver contactResolver;
  final CallErrorReporter callErrorReporter;
  final bool sendPresenceSettings;

  /// What the deployment lets a call do, as one value rather than a flag per
  /// feature: the pull-video strategy, whether the core takes `peer_message`
  /// (an older core closes the signaling socket with code 4600 on an unknown
  /// request, so [_sendMediaState] is suppressed unless it does), and the
  /// capabilities the UI reads. The same value the call screen gets.
  final CallCapabilitiesConfig capabilities;

  /// Decides whether leaving the call screen moves an audio call to the loudspeaker.
  final SpeakerOnMinimize _speakerOnMinimize;

  /// How long a merge, or a rejoin the server took, may wait for the room's
  /// offer before this client gives the calls back; see
  /// the conference's assembly wait. Longer than the server's own deadline for a
  /// merge, so its word wins whenever the socket is alive.
  final Duration conferenceAssemblyTimeout;

  final VoidCallback? onCallEnded;
  final OnDiagnosticReportRequested onDiagnosticReportRequested;

  /// Counts the ICE failures that are put down to the relay the call was, or
  /// was not, offered. Apart from the crash report of the same failure, which
  /// carries the detail and is not a count.
  final OnIceFailureFound? onIceFailureFound;

  /// Whether the voice noise reduction failed to start on the open microphone; absent where the
  /// platform has none.
  final ValueListenable<bool>? voiceNoiseReductionFailed;

  StreamSubscription<ConnectivityResult>? _connectivityChangedSubscription;
  StreamSubscription<void>? _foregroundCallPushSubscription;
  late final RenegotiationCoordinator _renegotiationCoordinator;

  final _offerHolds = OfferHolds();

  /// Auto-hides the slowlink network-quality indicator once events stop, and
  /// drives the brief "recovered" confirmation. Keyed by callId; rescheduling
  /// the same key resets the countdown, so a steady stream of slowlink events
  /// keeps the indicator visible.
  final _slowlinkDebounce = DebounceMap<String>(const Duration(seconds: 2));

  /// Per-call slowlink hit counter; feeds the severity heuristic (more frequent
  /// events escalate severity). Cleared when the indicator is hidden.
  final Map<String, int> _slowlinkHits = {};

  /// The far end's updates of each call and the offers of our own that wait
  /// behind them: decides, the bloc does what it says.
  final _remoteUpdates = RemoteUpdateNegotiation();

  /// Signaling error code meaning the call no longer exists on the server.
  ///
  /// Named because two handlers read it and a bare 410 says nothing: it is the
  /// difference between a request that failed and a call that is already gone.
  static const _callGoneErrorCode = 410;

  /// Owns when the app's own ringback tone is heard on an outgoing call: the
  /// wait for possible network audio, and every reason to go silent again.
  late final _ringback = OutgoingRingbackController(
    play: _mediaManager.playRingbackSound,
    stop: _mediaManager.stopRingbackSound,
    isWanted: (callId) => state.retrieveActiveCall(callId)?.shouldPlayLocalRingback ?? false,
  );

  late final CallSignaling _callSignaling;
  late final StreamSubscription<SignalingModuleEvent> _signalingSubscription;
  late final SignalingReconnect _reconnectController;
  Timer? _presenceInfoSyncTimer;

  late final CallPeerConnectionManager _callPeerConnectionManager;
  late final HandshakeProcessor _handshakeProcessor;

  /// The conference room this client hosts: its mixer connection, the wait
  /// for its offer, the codecs of its legs and every step of its life. The
  /// bloc hands it the room's events and the user's requests, gives it the
  /// calls through [_BlocConferenceCalls] and carries out what it asks
  /// ([_onConferenceCommand], [_onConferenceStep]).
  late final ConferenceRoom _room;

  /// The conversation the last tap on the room's screen asked for, while the
  /// hold or unhold it dispatched is still in flight; `null` when nothing is.
  ///
  /// Two things need it. A second tap on the same conversation must not ask
  /// again, and a tap back to the room must hold a call that a switch has not
  /// finished resuming - such a call still reads held, so the live-call rule
  /// alone would leave it to come up after the room was meant to be back.
  ConversationTarget? _conversationSwitchInFlight;

  final ConnectivityService _connectivityService;

  /// Where the app is: the room's video and [CallState.currentAppLifecycleState]
  /// follow it, and a call that needs signaling while the app is not in front
  /// asks for a reconnect at once.
  final AppLifecycle _appLifecycle;

  /// The one screen share there is, of a call or of a room: where it goes, when it may start and
  /// stop, its steps. The bloc runs the steps that touch a connection in the mutation queue;
  /// [CallState.screenShare] follows every change of it (`_ScreenShareChanged`).
  late final ScreenShareCoordinator _screenShare;

  CallBloc({
    required this.callLogsRepository,
    required void Function(String callId, String callerName) onMissedCall,
    required this.linesStateRepository,
    required this.presenceInfoRepository,
    required this.dialogInfoRepository,
    required this.presenceSettingsRepository,
    required this.queuedTerminationRequestsRepository,
    required this.resolveOutgoingFromNumber,
    required this.onSessionMissedReported,
    required this.submitNotification,
    required this.callkeep,
    required this.userMediaBuilder,
    required this.contactResolver,
    required this.callErrorReporter,
    required this.sendPresenceSettings,
    required this.capabilities,
    required this.onDiagnosticReportRequested,
    this.onIceFailureFound,
    this.isCameraPermissionGranted,
    this.sdpMunger,
    this.sdpSanitizer,
    this.webRtcOptionsBuilder,
    this.iceFilter,
    this.peerConnectionPolicyApplier,
    required CallSignaling callSignaling,
    required SignalingReconnect signalingReconnect,
    required Stream<SignalingModuleEvent> signalingEvents,
    required CallPeerConnectionManager callPeerConnectionManager,
    required ConnectivityService connectivityService,
    required AppLifecycle appLifecycle,
    required ScreenCapturer screenCapturer,
    this.onCallEnded,
    this.voiceNoiseReductionFailed,
    Stream<void>? foregroundCallPushSignal,
    this.conferenceAssemblyTimeout = const Duration(seconds: 20),
    this.declineUpdateReplyWait = const Duration(seconds: 3),
    bool Function()? speakerOnMinimize,
    CallMediaManager? mediaManager,
    Timer Function(Duration, void Function())? roomOfferDeadlineTimer,
    Timer Function(Duration, void Function())? renegotiationReplayTimer,
    Timer Function(Duration, void Function())? pullResumeTimer,
    Future<void> Function(Duration)? renegotiationUpdatingDelay,
    Timer Function(Duration, void Function())? roomCodecMoveTimer,
    Set<RTPCodec> conferenceAudioCodecs = EncodingConfig.defaultConferenceAudioCodecs,
    List<Enableble<RTPCodecProfile>>? Function()? conferenceAudioProfiles,
  }) : _onMissedCall = onMissedCall,
       _connectivityService = connectivityService,
       _appLifecycle = appLifecycle,
       _speakerOnMinimize = SpeakerOnMinimize(isEnabled: speakerOnMinimize ?? () => false),
       super(
         CallState(
           conferenceVideo: capabilities.isConferenceVideoEnabled,
           screenShareSupported: screenCapturer.isSupported,
         ),
       ) {
    _mediaManager = mediaManager ?? CallMediaManager(callkeep: callkeep);
    _room = ConferenceRoom(
      calls: _BlocConferenceCalls(this),
      signaling: callSignaling,
      callkeep: callkeep,
      capabilities: capabilities,
      onCommand: _onConferenceCommand,
      onStep: _onConferenceStep,
      onNotice: _onConferenceNotice,
      onError: callErrorReporter.handle,
      factory: callPeerConnectionManager.factory,
      userMediaBuilder: userMediaBuilder,
      assemblyTimeout: conferenceAssemblyTimeout,
      offerDeadlineTimer: roomOfferDeadlineTimer,
      audioCodecs: conferenceAudioCodecs,
      audioProfiles: conferenceAudioProfiles,
      codecMoveTimer: roomCodecMoveTimer,
    );
    _renegotiationCoordinator = RenegotiationCoordinator(
      onCommand: _executeRenegotiationCommand,
      createTimer: renegotiationReplayTimer,
      delay: renegotiationUpdatingDelay,
      createPullResumeTimer: pullResumeTimer,
    );
    _callSignaling = callSignaling;
    _callPeerConnectionManager = callPeerConnectionManager;
    _pulledCallResumer = PulledCallResumer(
      coordinator: _renegotiationCoordinator,
      signaling: callSignaling,
      peerConnection: callPeerConnectionManager.retrieve,
      readCall: _pulledCallView,
      prepareOffer: _prepareResumeOffer,
    );
    _handshakeProcessor = HandshakeProcessor(queuedTerminationRequestsRepository: queuedTerminationRequestsRepository);
    _screenShare = ScreenShareCoordinator(
      capturer: screenCapturer,
      userMedia: userMediaBuilder,
      room: () => _room.video,
      onEndedOutside: () => _askScreenShareStop(ScreenShareStopReason.endedOutside),
      onChanged: _onScreenShareChanged,
    );
    _reconnectController = signalingReconnect;

    voiceNoiseReductionFailed?.addListener(_onVoiceNoiseReductionFailed);

    _foregroundCallPushSubscription = foregroundCallPushSignal?.listen(
      (_) => _reconnectController.notifyForceReconnect(),
    );

    // Translates the call feature's signaling events - what the shell's
    // SignalingInbound routes to calls - into BLoC state-transition events.
    // Reconnect scheduling and notification decisions are fully handled by
    // [_reconnectController] — this listener only drives [CallState] changes.
    _signalingSubscription = signalingEvents.listen((event) {
      switch (event) {
        case SignalingConnecting():
          add(const _SignalingClientEvent.connecting());
        case SignalingConnected():
          // TODO: this listener should only turn module events into bloc
          // events. Done here because the handshake below is taken in
          // directly, not through the queue, and must find the calls owed;
          // rework once the handshake goes through the bloc's queue.
          _renegotiationCoordinator.signalingConnected(state.connectedCalls.map((call) => call.callId));
          add(const _SignalingClientEvent.connected());
        case SignalingConnectionFailed(:final error):
          add(_SignalingClientEvent.failed(error));
        case SignalingDisconnecting():
          add(const _SignalingClientEvent.disconnecting());
        case SignalingDisconnected(:final code, :final reason):
          add(_SignalingClientEvent.disconnected(code, reason));
        case SignalingHandshakeReceived(:final handshake):
          _handleHandshakeReceived(handshake);
        case SignalingProtocolEvent(:final event):
          // TODO: this listener should only turn module events into bloc
          // events. An update of the far end is numbered here because the
          // handshake, taken in directly, sets the count of updates as it
          // arrives, and a number given in a queued handler would come after
          // it; rework once the handshake goes through the bloc's queue.
          _handleSignalingEvent(event);
      }
    });

    on<CallStarted>(_onCallStarted, transformer: sequential());
    on<_AppLifecycleStateChanged>(_onAppLifecycleStateChanged, transformer: sequential());
    on<_ConnectivityResultChanged>(_onConnectivityResultChanged, transformer: sequential());
    on<_VoiceNoiseReductionFailedChanged>(_onVoiceNoiseReductionFailedChanged, transformer: sequential());
    on<_NavigatorMediaDevicesChange>(_onNavigatorMediaDevicesChange, transformer: debounce());
    on<_IceRestartTriggered>(_onIceRestartTriggered, transformer: sequential());
    on<_RegistrationChange>(_onRegistrationChange, transformer: droppable());
    on<_ResetStateEvent>(_onResetStateEvent, transformer: droppable());
    on<_SignalingClientEvent>(_onSignalingClientEvent, transformer: restartable());
    on<_HandshakeSignalingEventState>(_onHandshakeSignalingEventState, transformer: sequential());
    on<_CallSignalingEvent>(_onCallSignalingEvent, transformer: sequential());
    on<_CallPushEventIncoming>(_onCallPushEventIncoming, transformer: sequential());
    on<_RestoreAcceptedCall>(_onRestoreAcceptedCall, transformer: sequential());
    on<CallControlEvent>(
      _onCallControlEvent,
      transformer: (events, mapper) => StreamGroup.merge([
        droppable<CallControlEvent>().call(events.where((e) => e is _CallControlEventStarted), mapper),
        sequential<CallControlEvent>().call(events.where((e) => e is! _CallControlEventStarted), mapper),
      ]),
    );
    on<_CallPerformEvent>(_onCallPerformEvent, transformer: sequential());
    on<_PeerConnectionEvent>(_onPeerConnectionEvent, transformer: sequential());
    on<CallScreenEvent>(_onCallScreenEvent, transformer: sequential());
    on<CallConfigEvent>(_onConfigEvent, transformer: sequential());
    on<_GlobalEvent>(_onGlobalEvent, transformer: sequential());
    on<_CallMutationEvent>(_onCallMutationEvent, transformer: sequential());
    on<_ScreenShareChanged>(_onScreenShareStatusChanged, transformer: sequential());

    navigator.mediaDevices.ondevicechange = (event) {
      add(const _NavigatorMediaDevicesChange());
    };

    _appLifecycle.state.addListener(_onAppLifecycleState);

    callkeep.setDelegate(this);

    if (sendPresenceSettings) {
      _presenceInfoSyncTimer = Timer.periodic(const Duration(seconds: 5), (_) => syncPresenceSettings());
    }
  }

  @override
  Future<void> close() async {
    callkeep.setDelegate(null);

    _appLifecycle.state.removeListener(_onAppLifecycleState);
    navigator.mediaDevices.ondevicechange = null;

    voiceNoiseReductionFailed?.removeListener(_onVoiceNoiseReductionFailed);

    await _connectivityChangedSubscription?.cancel();
    await _foregroundCallPushSubscription?.cancel();

    // First, so nothing below can leave a pending start behind or the tone on.
    await _ringback.stopAll().catchError((Object e) {
      _logger.warning('close: stopping the ringback failed', e);
    });

    _presenceInfoSyncTimer?.cancel();

    _renegotiationCoordinator.dispose();
    _room.dispose();

    _slowlinkDebounce.dispose();
    _slowlinkHits.clear();
    _remoteUpdates.clear();

    await _signalingSubscription.cancel();

    // Before the connections go: a capture and its foreground service must not outlive the calls.
    await _screenShare.dispose();

    for (final activeCall in state.activeCalls) {
      await _releaseLocalStream(activeCall.localStream);
    }

    await _callPeerConnectionManager.dispose();

    await super.close();

    // After the handlers have stopped, not before: super.close() is what
    // waits for one that is mid-answer, and a teardown racing it would find
    // nothing to close and leave the microphone captured.
    await _room.teardown();
  }

  /// Takes no event once the bloc is closed, where a bloc throws.
  ///
  /// The close waits for the handlers that are still running, and what they
  /// add next has no handler to go to. Neither has what arrives later from
  /// outside: a peer connection keeps reporting after its own close - the
  /// states of that closing, a candidate gathered a moment earlier - and the
  /// bloc closes its connections when it closes itself. Thrown, such an event
  /// ends the handler where it stands, in the middle of its clean-up, and is
  /// recorded as a crash of the app.
  ///
  /// A request of the platform is the exception, see [_perform].
  @override
  void add(CallEvent event) {
    if (isClosed) {
      _logger.info(() => 'add: ${event.runtimeType} ignored, the bloc is closed');
      return;
    }
    super.add(event);
  }

  @override
  void onError(Object error, StackTrace stackTrace) {
    super.onError(error, stackTrace);
    _logger.warning('onError', error, stackTrace);
    // onError stays a pure logger by design: it has no call context (only error +
    // stackTrace) and a live call must survive a transient signaling drop. Finalizing
    // a call whose signaling is lost is handled by the disconnect/hangup/ICE paths.
    // See docs/features/call_arch.md, section
    // "Signaling edges (onChange / onError)" > "Call finalization on signaling loss (onError)".
  }

  /// Starts the count of each call's updates from what the handshake's log
  /// shows, before anything heard after it is counted on top.
  void _countUpdatesIn(StateHandshake handshake) {
    _remoteUpdates.handshakeShows({
      for (final line in [...handshake.lines, handshake.guestLine].whereType<Line>())
        line.callId: CallUpdateHistory(line.callLogs).count,
    });
  }

  /// Takes in an event the signaling session sends while it is up: turns it
  /// into the bloc's own event and adds it, which queues it for its handler.
  /// An update of the far end is numbered as the next one of its call.
  void _handleSignalingEvent(Event event) {
    if (RoomVideo.isEvent(event)) {
      add(_CallMutationEvent.conferenceVideo(event));
    } else if (event is UpdatingCallEvent) {
      _queueUpdate(event, _remoteUpdates.heardLive(event));
    } else if (event.toCallEvent(activeCalls: state.activeCalls) case final callEvent?) {
      add(callEvent);
    }
  }

  /// Queues an update of the far end for its handler with the [attempt]
  /// [RemoteUpdateNegotiation] opened for it, which both stages of the
  /// handler carry and the last one ends ([_endUpdateAttempt]). No attempt:
  /// the update is being answered or was answered, and is not queued again.
  void _queueUpdate(UpdatingCallEvent update, CallUpdateAttempt? attempt) {
    if (attempt == null) {
      _logger.info('_queueUpdate: an update of call ${update.callId} is handled already, skipping');
      return;
    }
    // On arrival, not in the handler: the offer may queue behind other events.
    _renegotiationCoordinator.pullServerOfferReceived(update.callId);
    add(update.toCallEvent(attempt: attempt));
  }

  @override
  void onChange(Change<CallState> change) {
    super.onChange(change);

    _notifyReconnectOfCallActivity(change);
    // Not after close(): the room's connection is being torn down then.
    if (!isClosed) _room.planAudio(change.nextState.roomAudio, change.nextState.conference.legs.keys);
    _dropStaleConversationSwitch(change);
    _followActiveCallList(change);
    _followLinkedCall(change);
    _followScreenShare(change.nextState);
    if (!isClosed) {
      _room.video.onCallsChanged(
        change.nextState.activeCalls.map((call) => call.line),
        hostsRoom: change.nextState.conference.isPresent,
      );
    }
    _logStatusTransitions(change);
    _handleRegistrationChange(change);

    linesStateRepository.setState(change.nextState.toLinesState());
    _handleSignalingSessionError(
      previous: change.currentState.callServiceState,
      current: change.nextState.callServiceState,
    );

    if (change.nextState.activeCalls.length < change.currentState.activeCalls.length) {
      onCallEnded?.call();
    }

    /// Manages global side effects triggered by call lifecycle transitions.
    /// Key responsibility:
    /// - **iOS Audio Reset:** On the start of the *first* call, it forces the
    ///   audio route back to the Receiver (Earpiece). This prevents the "sticky speaker"
    ///   issue where iOS remembers the Speaker output from a previous session.
    _handleCallLifecycleTransitions(
      previousCalls: change.currentState.activeCalls,
      currentCalls: change.nextState.activeCalls,
    );
  }

  /// Moves the linked call on from the one place every way it can end passes
  /// through: the state.
  ///
  /// The linked call can go from a refused native start, a signaling wait
  /// that timed out, a media or offer failure, a hangup with any code, or the
  /// person ending it - each in its own handler, some outside the mutation
  /// queue. Hooking the give-back into each would leave the next new failure
  /// path holding the anchor on hold for good, so it hangs on the call's
  /// disappearance instead; the handlers only note why, where they know it.
  /// The same goes for the anchor disappearing first.
  void _followLinkedCall(Change<CallState> change) {
    final linked = change.nextState.linkedCall;
    if (linked == null || isClosed) return;
    final previous = change.currentState;
    final next = change.nextState;

    if (previous.retrieveActiveCall(linked.callId) != null && next.retrieveActiveCall(linked.callId) == null) {
      add(_CallMutationEvent.linkedCallFinish(linked.callId));
      return;
    }
    // A call joining the room is for the room, not for the leg it was placed
    // through: that leg leaving is one person going, not the conversation.
    final anchorGone = linked.intoRoom
        ? previous.conference.isPresent && !next.conference.isPresent
        : previous.retrieveActiveCall(linked.anchorCallId) != null &&
              next.retrieveActiveCall(linked.anchorCallId) == null;
    if (anchorGone) {
      add(_CallMutationEvent.linkedCallDetach(linked.callId));
      return;
    }

    if (linked.awaitingRoom &&
        previous.conference.phase != ConferencePhase.active &&
        next.conference.phase == ConferencePhase.active) {
      add(_CallMutationEvent.linkedCallJoin(linked.callId));
    }
  }

  /// Tells the reconnect controller every flip of the call-active state, in
  /// front or not: the controller follows the app lifecycle itself and needs
  /// to know whether a call is active when the app leaves the front (a call
  /// keeps signaling reconnecting) and when the last call ends out of front
  /// (signaling is let go). A call that becomes active while the app is not
  /// in front - put away, or inactive under the system's call screen (CallKit
  /// on iOS) - and signaling is down also asks for a reconnect at once, so
  /// signaling can carry it without waiting for the backoff timer or the next
  /// lifecycle or network event. See docs/features/call_arch.md, section
  /// "Signaling edges (onChange / onError)" > "Call-active edge".
  void _notifyReconnectOfCallActivity(Change<CallState> change) {
    if (change.currentState.isActive == change.nextState.isActive) return;

    final hasActiveCalls = change.nextState.isActive;
    _reconnectController.notifyHasActiveCalls(hasActiveCalls: hasActiveCalls);
    final lifecycleState = _appLifecycle.state.value;
    final notInFront = isAppLifecycleAway(lifecycleState) || lifecycleState == AppLifecycleState.inactive;
    if (hasActiveCalls && notInFront && !_callSignaling.isConnected) {
      _reconnectController.notifyForceReconnect();
    }
  }

  /// No room, no two conversations to move between - and so nothing in flight
  /// between them either.
  void _dropStaleConversationSwitch(Change<CallState> change) {
    if (!change.nextState.conference.isPresent) {
      _conversationSwitchInFlight = null;
    }
  }

  /// Gives a call that appears a peer connection to hold, and disposes the one
  /// a call that left was holding.
  void _followActiveCallList(Change<CallState> change) {
    final currentActiveCallUuids = Set.from(change.currentState.activeCalls.map((e) => e.callId));
    _logger.fine('onChange currentActiveCallUuids: $currentActiveCallUuids');
    final nextActiveCallUuids = Set.from(change.nextState.activeCalls.map((e) => e.callId));
    _logger.fine('onChange nextActiveCallUuids: $nextActiveCallUuids');

    for (final removeUuid in currentActiveCallUuids.difference(nextActiveCallUuids)) {
      // Disposal is intentionally not awaited to avoid blocking the Bloc processing loop.
      // The CallPeerConnectionManager implements an internal "disposal barrier" (via _pendingDisposals)
      // which guarantees that any subsequent createPeerConnection() for this CallId will
      // automatically wait for this disposal to finish before proceeding.
      _callPeerConnectionManager.disposePeerConnection(removeUuid).catchError((error, stackTrace) {
        _logger.warning('Error disposing peer connection for $removeUuid', error, stackTrace);
      });
    }

    for (final addUuid in nextActiveCallUuids.difference(currentActiveCallUuids)) {
      _callPeerConnectionManager.add(addUuid);
    }
  }

  void _logStatusTransitions(Change<CallState> change) {
    final currentProcessingStatuses = Set.from(
      change.currentState.activeCalls.map((e) => '${e.line}:${e.processingStatus.name}'),
    ).join(', ');
    final nextProcessingStatuses = Set.from(
      change.nextState.activeCalls.map((e) => '${e.line}:${e.processingStatus.name}'),
    ).join(', ');
    if (currentProcessingStatuses != nextProcessingStatuses) {
      _logger.info(() => 'status transitions: $currentProcessingStatuses -> $nextProcessingStatuses');
    }
  }

  /// RegistrationStatus can be null if the signaling state
  /// was not yet fully initialized. In this case, RegistrationStatus was made nullable to indicate that signaling has not been initialized yet.
  ///
  /// This scenario is particularly relevant when a call is triggered before the app
  /// is fully active, such as via [CallkeepDelegate.continueStartCallIntent]
  /// (e.g., from phone recents). That callback is delivered on iOS only - Android
  /// has no equivalent, so the scenario cannot arise there.
  void _handleRegistrationChange(Change<CallState> change) {
    final newRegistration = change.nextState.callServiceState.registration;
    final previousRegistration = change.currentState.callServiceState.registration;

    if (newRegistration != previousRegistration && newRegistration != null) {
      _logger.fine('_onRegistrationChange: $newRegistration to $previousRegistration');

      final newRegistrationStatus = newRegistration.status;
      final previousRegistrationStatus = previousRegistration?.status;

      if (previousRegistrationStatus?.isRegistered == false && newRegistrationStatus.isRegistered == true) {
        presenceSettingsRepository.resetLastSettingsSync();
        // submitNotification(AppOnlineNotification());
      }

      if (previousRegistrationStatus?.isRegistered == true && newRegistrationStatus.isRegistered == false) {
        // submitNotification(AppOfflineNotification());
      }

      if (newRegistrationStatus.isFailed == true || newRegistrationStatus.isUnregistered == true) {
        add(const _ResetStateEvent.completeCalls());
      }

      if (newRegistrationStatus.isFailed == true) {
        _logger.severe('Registration failed - code: ${newRegistration.code}, reason: ${newRegistration.reason}');

        final knownCode = SignalingRegistrationFailedCode.values.byCode(newRegistration.code);
        if (knownCode != SignalingRegistrationFailedCode.sipServerUnavailable) {
          // TODO?: maybe not skip serviceUnavaliable error recodring,
          // skipping for maintance windows is ok, but if this error happens in the wild it can be a sign of a bigger issue that we want to be aware
          CrashlyticsUtils.recordError(
            'CallBloc.Registration failed - code: ${newRegistration.code}, reason: ${newRegistration.reason}',
            information: [
              'newRegistration.code: ${newRegistration.code}',
              'newRegistration.reason: ${newRegistration.reason}',
              'newRegistration.status: ${newRegistration.status}',
              'previousRegistration?.code: ${previousRegistration?.code}',
              'previousRegistration?.reason: ${previousRegistration?.reason}',
              'previousRegistration?.status: ${previousRegistration?.status}',
            ],
          );
        }
      }
    }
  }

  /// Analyzes changes in the active call list to trigger specific lifecycle hooks.
  ///
  /// This method identifies keys transitions:
  /// * **First Call Started (`0 -> 1`):** A cold start of the calling session.
  ///     Crucial for initializing hardware resources (e.g., resetting speaker output on iOS).
  /// * **Last Call Ended (`N -> 0`):** The termination of the calling session.
  ///     Used for global cleanup and resource release.
  void _handleCallLifecycleTransitions({
    required List<ActiveCall> previousCalls,
    required List<ActiveCall> currentCalls,
  }) {
    final wasEmpty = previousCalls.isEmpty;
    final isEmpty = currentCalls.isEmpty;

    // First call started (0 → 1).
    if (wasEmpty && !isEmpty) unawaited(_mediaManager.setSpeaker(enabled: false));

    // Last call ended (N → 0).
    if (!wasEmpty && isEmpty) {
      unawaited(_mediaManager.setSpeaker(enabled: false));
      _mediaManager.clearCommunicationDevice();
    }
  }

  /// Reacts to mid-call video state transitions and adjusts audio routing.
  ///
  /// Only handles transitions for EXISTING calls (prevCall != null).
  /// Called once after getUserMedia completes for a video call.
  ///
  /// At this point AudioSwitch has been activated (getUserMedia triggers
  /// AudioSwitchManager.start → activate) and the PhoneConnection exists
  /// in Telecom, so setAudioDevice can route to speaker safely.
  Future<void> _onVideoStreamReady(String callId) async {
    final call = state.retrieveActiveCall(callId);
    if (call?.video == true) {
      await _mediaManager.onVideoEnabled(callId, speakerDevice: state.availableAudioDevices.getSpeaker);
    }
  }

  void _handleSignalingSessionError({required CallServiceState previous, required CallServiceState current}) {
    final signalingChanged =
        previous.signalingClientStatus != current.signalingClientStatus ||
        previous.lastSignalingDisconnectCode != current.lastSignalingDisconnectCode;

    if (!signalingChanged) return;

    if (current.signalingClientStatus == SignalingClientStatus.disconnect &&
        current.lastSignalingDisconnectCode is int) {
      final code = SignalingDisconnectCode.values.byCode(current.lastSignalingDisconnectCode as int);

      if (code == SignalingDisconnectCode.sessionMissedError) {
        _logger.info('Signaling session listener: session is missing ${current.lastSignalingDisconnectCode}');

        unawaited(onSessionMissedReported());
      }
    }
  }

  //

  Future<void> _onCallStarted(CallStarted event, Emitter<CallState> emit) async {
    // Initialize app lifecycle state
    final lifecycleState = _appLifecycle.state.value;
    emit(state.copyWith(currentAppLifecycleState: lifecycleState));
    _logger.fine('_onCallStarted initial lifecycle state: $lifecycleState');
    // The room's video starts from where the app is: a room that begins in
    // the background publishes its camera only once the app is back.
    if (lifecycleState != null) _room.video.onAppLifecycleChanged(lifecycleState);

    // Initialize connectivity state from the centralized service. The service
    // owns the call subsystem's subscription to `Connectivity().onConnectivityChanged`
    // and exposes a deduplicated stream of changes, so the bloc no longer
    // talks to the plugin directly.
    final connectivityState = _connectivityService.currentConnectivityResult;
    emit(
      state.copyWith(
        callServiceState: state.callServiceState.copyWith(networkStatus: connectivityState.toNetworkStatus()),
      ),
    );
    _logger.finer('_onCallStarted initial connectivity state: $connectivityState');

    // Subscribe to deduplicated future connectivity changes. The first replay
    // event from `Connectivity().onConnectivityChanged` is already filtered by
    // the service when it matches the cached initial value, so no bootstrap
    // call to the reconnect controller is needed here - the initial WS connect
    // is initiated by MainShell `..connect()` and runtime changes flow through
    // this subscription.
    _connectivityChangedSubscription = _connectivityService.connectivityResultStream.listen(
      (result) => add(_ConnectivityResultChanged(result)),
    );

    // Initial WS connect is initiated by MainShell `..connect()`; runtime
    // connectivity changes flow through the subscription above. No bootstrap
    // call to the reconnect controller is needed - calling notifyNetworkAvailable
    // here would proactively disconnect a healthy WS that just delivered the
    // handshake (the disconnect path inside notifyNetworkAvailable assumes a
    // real interface change, which a bootstrap snapshot is not).

    // flutter_webrtc's initialize is native only; on the web it throws.
    if (!kIsWeb) WebRTC.initialize(options: webRtcOptionsBuilder?.build());
  }

  Future<void> _onAppLifecycleStateChanged(_AppLifecycleStateChanged event, Emitter<CallState> emit) async {
    final appLifecycleState = event.state;
    _logger.fine('_onAppLifecycleStateChanged: $appLifecycleState');

    emit(state.copyWith(currentAppLifecycleState: appLifecycleState));
    _room.video.onAppLifecycleChanged(appLifecycleState);
  }

  void _onVoiceNoiseReductionFailed() => add(_VoiceNoiseReductionFailedChanged(voiceNoiseReductionFailed!.value));

  void _onVoiceNoiseReductionFailedChanged(_VoiceNoiseReductionFailedChanged event, Emitter<CallState> emit) {
    emit(state.copyWith(voiceNoiseReductionFailed: event.failed));
  }

  Future<void> _onConnectivityResultChanged(_ConnectivityResultChanged event, Emitter<CallState> emit) async {
    final connectivityResult = event.result;
    _logger.fine('_onConnectivityResultChanged: $connectivityResult');
    if (connectivityResult == ConnectivityResult.none) {
      _reconnectController.notifyNetworkUnavailable();
    } else {
      _reconnectController.notifyNetworkAvailable();

      // Restart ICE for all active calls to trigger faster recovery from connectivity loss.
      //
      //  - in network loss scenario restarts RTP from almost imediately compating to built-in WebRTC connectivity checks which can take around 10-20 seconds
      //  - in double network scenario (e.g already has mobile network, but also connected to wifi)
      //    it helps to switch to better network instead of staying on old until rtp breaks.
      //
      // ICE restart is debounced to allow the new network interface (e.g. VPN tunnel) to fully
      // initialize before probing starts. Calling restartIce() immediately after onConnectivityChanged
      // can cause ICE failure because the interface is registered but not yet ready to carry traffic.
      for (var activeCall in state.activeCalls) {
        if (!activeCall.processingStatus.hasPeerConnectionReady) {
          _logger.info(
            '_onConnectivityResultChanged: skipping ICE restart for call ${activeCall.callId} — PC not ready (status: ${activeCall.processingStatus})',
          );
          continue;
        }
        _logger.info(
          '_onConnectivityResultChanged: scheduling ICE restart for call ${activeCall.callId} (status: ${activeCall.processingStatus})',
        );
        _scheduleIceRestart(activeCall.callId);
      }
    }

    emit(
      state.copyWith(
        callServiceState: state.callServiceState.copyWith(networkStatus: connectivityResult.toNetworkStatus()),
      ),
    );
  }

  Future<void> _onNavigatorMediaDevicesChange(_NavigatorMediaDevicesChange event, Emitter<CallState> emit) async {
    if (!_mediaManager.reportsRouteAfterEveryRequest) return;

    // Cleanup devices info if change happened after hangup
    // to avoid presenting stale data on next call initialization
    if (state.activeCalls.isEmpty) {
      return emit(state.copyWith(availableAudioDevices: [], audioDevice: null, audioDeviceRequest: null));
    }

    final route = await _mediaManager.readRoute();

    // A request the platform is still working on outlives this report: the route read now is one
    // on the way to the device asked for. A request that is over is replaced by what was read.
    final request = state.audioDeviceRequest;
    emit(
      state.copyWith(
        availableAudioDevices: route.available,
        audioDevice: route.current,
        audioDeviceRequest: request != null && !request.applied ? request : null,
      ),
    );
  }

  // processing the registration event change

  /// A registration reported by the handshake or by an event of the connection the app has
  /// now, so it is this connection's ([CallServiceState.registrationIsCurrent]).
  Future<void> _onRegistrationChange(_RegistrationChange event, Emitter<CallState> emit) async {
    emit(
      state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          registration: event.registration,
          registrationIsCurrent: true,
        ),
      ),
    );
  }

  // processing the handling of the app state
  Future<void> _onResetStateEvent(_ResetStateEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _ResetStateEventCompleteCalls() => __onResetStateEventCompleteCalls(event, emit),
      _ResetStateEventCompleteCall() => __onResetStateEventCompleteCall(event, emit),
    };
  }

  Future<void> __onResetStateEventCompleteCalls(_ResetStateEventCompleteCalls event, Emitter<CallState> emit) async {
    _logger.warning('__onResetStateEventCompleteCalls: ${state.activeCalls}');

    // Everything is going away, and the per-call teardowns below are droppable -
    // silence the tone once, here, instead of relying on each of them arriving.
    await _ringback.stopAll();

    // The wait goes with the room: left running, its deadline and an answer
    // still in flight would speak for a room this client has forgotten. An
    // invitation to somebody else's room's video goes too.
    await _room.forget(_conferenceWrite(emit));

    for (var element in state.activeCalls) {
      add(_ResetStateEvent.completeCall(element.callId));
    }
  }

  Future<void> __onResetStateEventCompleteCall(_ResetStateEventCompleteCall event, Emitter<CallState> emit) async {
    _logger.warning('__onResetStateEventCompleteCall: ${event.callId}');

    // Before the teardown, which may throw: a replay or ICE restart left armed
    // would otherwise fire for a call that is gone.
    _renegotiationCoordinator.callRemoved(event.callId);
    _offerHolds.callRemoved(event.callId);
    _slowlinkDebounce.cancel(event.callId);
    _slowlinkHits.remove(event.callId);
    _remoteUpdates.forget(event.callId);
    await _ringback.stop(event.callId);

    try {
      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          return activeCall.copyWith(processingStatus: CallProcessingStatus.disconnecting);
        }),
      );

      await state.performOnActiveCall(event.callId, (activeCall) async {
        // Release the local stream before closing the peer connection: on Android stopping a track
        // only disables it, and WebRTC stops the microphone only while the track is still on a
        // sender.
        try {
          await _releaseLocalStream(activeCall.localStream);
        } catch (e) {
          _logger.warning('__onResetStateEventCompleteCall: _releaseLocalStream error $e');
        }

        // If the peer connection was already completed with an error (e.g. UserMediaError in the
        // answer path), disposePeerConnection may throw. Wrap it so that callkeep notification
        // always runs.
        try {
          await _callPeerConnectionManager.disposePeerConnection(activeCall.callId);
        } catch (e) {
          _logger.warning('__onResetStateEventCompleteCall: disposePeerConnection error $e');
        }

        await callkeep.reportEndCall(
          activeCall.callId,
          activeCall.displayName ?? activeCall.handle.value,
          event.endReason,
        );
      });
      _removeActiveCall(event.callId, emit);
    } catch (e) {
      _logger.warning('__onResetStateEventCompleteCall: $e');
    }
  }

  // processing signaling client events

  Future<void> _onSignalingClientEvent(_SignalingClientEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _SignalingClientEventConnecting() => __onSignalingClientEventConnecting(event, emit),
      _SignalingClientEventConnected() => __onSignalingClientEventConnected(event, emit),
      _SignalingClientEventFailed() => __onSignalingClientEventFailed(event, emit),
      _SignalingClientEventDisconnecting() => __onSignalingClientEventDisconnecting(event, emit),
      _SignalingClientEventDisconnected() => __onSignalingClientEventDisconnected(event, emit),
    };
  }

  Future<void> __onSignalingClientEventConnecting(
    _SignalingClientEventConnecting event,
    Emitter<CallState> emit,
  ) async {
    emit(
      state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          signalingClientStatus: SignalingClientStatus.connecting,
          lastSignalingClientConnectError: null,
          lastSignalingClientDisconnectError: null,
          lastSignalingDisconnectCode: null,
        ),
      ),
    );
  }

  Future<void> __onSignalingClientEventConnected(_SignalingClientEventConnected event, Emitter<CallState> emit) async {
    // Renegotiate active calls if there was reconnect
    //
    // Important to do in case if there was connection loss for a while and then webrtc detects network loss and restarts ice e.g
    // user turn off all network interfaces >> __onPeerConnectionEventIceConnectionStateChanged >> RTCIceConnectionStateFailed >> peerConnection.restartIce() >> onRenegotiationNeeded >> __onMutationRenegotiate >> if(!signalingConnected) return;
    // user turn on network interfaces >> _onSignalingClientEventConnected >> the handshake >> safeRenegotiate
    //
    // The renegotiation goes out from the handshake of this connection, not
    // from here: the calls are marked owed as the connection is reported
    // (see [RenegotiationCoordinator.signalingConnected]).
    for (final callId in state.connectedCalls.map((call) => call.callId)) {
      // A call that still holds its own offer was marked updating by that
      // offer's interim acknowledgement on the lost session; its answer will
      // not come on this one, and the flag would hold the replay back forever.
      if (_renegotiationCoordinator.replayableOffer(callId) != null) {
        emit(_updateSettled(callId));
      }
    }

    emit(
      state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          signalingClientStatus: SignalingClientStatus.connect,
          lastSignalingClientConnectError: null,
          lastSignalingDisconnectCode: null,
        ),
      ),
    );
  }

  Future<void> __onSignalingClientEventFailed(_SignalingClientEventFailed event, Emitter<CallState> emit) async {
    // Ahead of anything awaited: the next session's handshake reads it.
    _room.onSessionLost();
    if (emit.isDone) return;
    emit(
      state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          signalingClientStatus: SignalingClientStatus.failure,
          lastSignalingClientConnectError: event.error,
        ),
      ),
    );
  }

  Future<void> __onSignalingClientEventDisconnecting(
    _SignalingClientEventDisconnecting event,
    Emitter<CallState> emit,
  ) async {
    // Ahead of anything awaited: the next session's handshake reads it.
    _room.onSessionLost();
    emit(
      state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          signalingClientStatus: SignalingClientStatus.disconnecting,
          lastSignalingClientConnectError: null,
        ),
      ),
    );
  }

  Future<void> __onSignalingClientEventDisconnected(
    _SignalingClientEventDisconnected event,
    Emitter<CallState> emit,
  ) async {
    // Ahead of anything awaited: the next session's handshake reads it.
    _room.onSessionLost();
    final code = SignalingDisconnectCode.values.byCode(event.code ?? -1);

    // Notification decisions are handled by SignalingReconnectController via its
    // onConnectionFailed callback (the shell's, reportSignalingFailure). This
    // method only updates [CallState].

    CallState newState = state.copyWith(
      callServiceState: state.callServiceState.copyWith(
        signalingClientStatus: SignalingClientStatus.disconnect,
        lastSignalingDisconnectCode: event.code,
      ),
    );

    if (code == SignalingDisconnectCode.appUnregisteredError) {
      add(const _CallSignalingEvent.registration(RegistrationStatus.unregistered));
    } else if (code == SignalingDisconnectCode.requestCallIdError) {
      state.activeCalls.where((e) => e.wasHungUp).forEach((e) => add(_ResetStateEvent.completeCall(e.callId)));
    } else if (code == SignalingDisconnectCode.controllerExitError) {
      _logger.info('__onSignalingClientEventDisconnected: skipping expected system unregistration notification');
    } else if (code == SignalingDisconnectCode.signalingKeepaliveTimeoutError) {
      // Keepalive timeout while backgrounded (Android network restrictions).
      // Keep lastSignalingDisconnectCode null so connectIssue is never shown.
      newState = state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          signalingClientStatus: SignalingClientStatus.disconnect,
          lastSignalingDisconnectCode: null,
        ),
      );
    } else if (code == SignalingDisconnectCode.controllerForceAttachClose) {
      // Server closed the connection because a duplicate signaling session was detected
      // (e.g. background push isolate still connected when main engine reconnects).
      // Keep lastSignalingDisconnectCode null so connectIssue is never shown.
      _logger.warning(
        '__onSignalingClientEventDisconnected: signaling race detected - '
        'server force-closed duplicate session (code=${event.code}, reason="${event.reason}").',
      );
      newState = state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          signalingClientStatus: SignalingClientStatus.disconnect,
          lastSignalingDisconnectCode: null,
        ),
      );
    } else if (code == SignalingDisconnectCode.controllerUnknownError) {
      // Server-side transient state after long inactivity or multi-device reconnect.
      // The subsequent reconnect resolves it; keep lastSignalingDisconnectCode null
      // so connectIssue status is never shown to the user.
      _logger.warning(
        '__onSignalingClientEventDisconnected: transient controllerUnknownError - '
        'silent reconnect (code=${event.code}, reason="${event.reason}").',
      );
      newState = state.copyWith(
        callServiceState: state.callServiceState.copyWith(
          signalingClientStatus: SignalingClientStatus.disconnect,
          lastSignalingDisconnectCode: null,
        ),
      );
    } else if (code.type == SignalingDisconnectCodeType.auxiliary) {
      /// Fun facts
      /// - in case of network disconnection on android this section is evaluating faster than [_onConnectivityResultChanged].
      /// - also in case of network disconnection error code is protocolError instead of normalClosure by unknown reason
      /// so we need to handle it here as regular disconnection
      _logger.info('__onSignalingClientEventDisconnected: socket goes down');
    }

    // The registration stays the last one the server reported, but it is no longer this
    // connection's: a failure left over from the lost one - the server was down, typically -
    // must not refuse a call placed between the next connect and its handshake. Marked here,
    // not on connect: the handshake is taken in outside the bloc's queue and can be applied
    // before a queued connect would run, while a disconnect always precedes it.
    emit(newState.copyWith(callServiceState: newState.callServiceState.copyWith(registrationIsCurrent: false)));
  }

  // processing call push events

  Future<void> _onCallPushEventIncoming(_CallPushEventIncoming event, Emitter<CallState> emit) async {
    final eventError = event.error;
    if (eventError != null) {
      // iOS only: CXProvider rejected the incoming call registration before it was
      // ever presented to the user (e.g. DND / Focus active, Call Directory blocklist,
      // missing VoIP entitlement, or unexpected CXProvider failure).
      //
      // Consequences:
      // - performEndCall will NOT fire (CallKit never registered the call).
      // - _callSignaling is very likely disconnected: VoIP push wakes the app
      //   before the WebSocket is established, so the CXProvider completion fires
      //   before signaling reconnects.
      //
      // Recovery path: when signaling reconnects the server replays the incoming
      // call event via the handshake. HandshakeProcessor generates a
      // HandleIncomingCallAction for the unknown callId, which re-enters
      // __onCallSignalingEventIncoming. At that point we have the SIP line and
      // can send a DeclineRequest immediately (see that method below).
      _logger.warning(
        '_onCallPushEventIncoming: OS rejected call registration '
        '(callId: ${event.callId}, error: $eventError) — server will be notified on next handshake',
      );
      return;
    }

    final contactName = (await contactResolver.resolve(event.handle.value))?.maybeName;
    final displayName = contactName ?? (event.displayName?.isEmpty == true ? null : event.displayName);

    // Re-check after the async gap: the signaling path may have created an entry
    // for this callId while contact resolution was in progress.
    if (state.activeCalls.any((c) => c.callId == event.callId)) {
      _logger.fine(
        '_onCallPushEventIncoming: callId ${event.callId} handled during contact resolution - skipping push duplicate',
      );
      return;
    }

    // The server may have hung this call up while the contact was being resolved: the hangup
    // found no call here and was reported to callkeep, which ends the connection when the
    // report gets through. Callkeep keeps that fact for the app, so it is asked here, after the
    // wait, before anything is shown.
    if (callkeep.wasEndedBeforePresented(event.callId)) {
      _logger.warning(
        '_onCallPushEventIncoming: callId ${event.callId} was hung up before it was held - not presented',
      );
      return;
    }

    emit(
      state.copyWithPushActiveCall(
        ActiveCall(
          direction: CallDirection.incoming,
          line: _kUndefinedLine,
          callId: event.callId,
          handle: event.handle,
          displayName: displayName,
          video: event.video,
          createdTime: clock.now(),
          processingStatus: CallProcessingStatus.incomingFromPush,
        ),
      ),
    );

    // Replace the display name in Callkeep if it differs from the one in the event
    // mostly needed for ios, coz android can do it on background fcm isolate directly before push
    // TODO:
    // - do it on backend side same as for messaging
    //   currently push notification contain display name from sip header
    if (displayName != event.displayName) {
      await callkeep.reportUpdateCall(event.callId, displayName: displayName);
    }

    // Function to verify speaker availability for the upcoming event, ensuring the speaker button is correctly enabled or disabled
    add(const _NavigatorMediaDevicesChange());

    // the rest logic implemented within _onSignalingStateHandshake on IncomingCallEvent from call logs processing
  }

  // processing handshake signaling events

  Future<void> _onHandshakeSignalingEventState(_HandshakeSignalingEventState event, Emitter<CallState> emit) async {
    emit(state.copyWith(linesCount: event.linesCount));
    _room.video.onSessionBack();

    add(_RegistrationChange(registration: event.registration));
  }

  // processing call signaling events

  Future<void> _onCallSignalingEvent(_CallSignalingEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _CallSignalingEventIncoming() => __onCallSignalingEventIncoming(event, emit),
      _CallSignalingEventRinging() => __onCallSignalingEventRinging(event, emit),
      _CallSignalingEventProceeding() => __onCallSignalingEventProceeding(event, emit),
      _CallSignalingEventProgress() => __onCallSignalingEventProgress(event, emit),
      _CallSignalingEventAccepted() => __onCallSignalingEventAccepted(event, emit),
      _CallSignalingEventHangup() => __onCallSignalingEventHangup(event, emit),
      _CallSignalingEventUpdating() => __onCallSignalingEventUpdating(event, emit),
      _CallSignalingEventCallUpdating() => __onCallSignalingEventCallUpdating(event, emit),
      _CallSignalingEventUpdated() => __onCallSignalingEventUpdated(event, emit),
      _CallSignalingEventDeclining() => __onCallSignalingEventDeclining(event, emit),
      _CallSignalingEventPeerMediaState() => __onCallSignalingEventPeerMediaState(event, emit),
      _CallSignalingEventPeerConferenceMute() => __onCallSignalingEventPeerConferenceMute(event, emit),
      _CallSignalingEventPeerConferenceHostAway() => __onCallSignalingEventPeerConferenceHostAway(event, emit),
      _CallSignalingEventTransfer() => __onCallSignalingEventTransfer(event, emit),
      _CallSignalingEventTransferring() => __onCallSignalingEventTransfering(event, emit),
      _CallSignalingEventTransferAccepted() => __onCallSignalingEventTransferAccepted(event, emit),
      _CallSignalingEventTransferFailed() => __onCallSignalingEventTransferFailed(event, emit),
      _CallSignalingEventNotifyRefer() => __onCallSignalingEventNotifyRefer(event, emit),
      _CallSignalingEventNotifyUnknown() => __onCallSignalingEventNotifyUnknown(event, emit),
      _CallSignalingEventRegistration() => __onCallSignalingEventRegistration(event, emit),
      _CallSignalingEventCallError() => __onCallSignalingEventCallError(event, emit),
    };
  }

  // processing global events

  Future<void> _onGlobalEvent(_GlobalEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _GlobalEventNumberPresenceUpdate() => __onGlobalEventNumberPresenceUpdate(event, emit),
      _GlobalEventNumberDialogsUpdate() => __onGlobalEventNumberDialogsUpdate(event, emit),
    };
  }

  /// Handles incoming call offer.
  ///
  /// - Creates a new full [ActiveCall] with offer and line.
  /// - Or enriches existing [ActiveCall] with line and offer if
  /// its placed by push [__onCallPushEventIncoming] before the signaling was initialized.
  ///
  /// - continues in  [__onCallControlEventAnswered], [__onCallPerformEventAnswered] or [__onCallControlEventEnded], [__onCallPerformEventEnded]
  ///
  /// Be aware the answering intent can be submitted before the full [ActiveCall].
  /// So the answering method [__onCallPerformEventAnswered] will wait until offer and line is assigned
  /// to the [ActiveCall] by logic below, do not change status in that case.
  Future<void> __onCallSignalingEventIncoming(_CallSignalingEventIncoming event, Emitter<CallState> emit) async {
    _logger.infoPretty(event.jsep?.sdp, tag: '__onCallSignalingEventIncoming');

    // An offer with no voice codec the person enabled cannot carry the call:
    // answered, it would go out with comfort noise and DTMF alone. It is
    // refused at once with 488. A call that came by push already rings (or
    // was answered) before the offer reaches this point: it is ended here as
    // a failed call, not left to the server's hangup, which would report it
    // as missed or leave an answered call waiting for media.
    final offered = event.jsep;
    if (offered != null && sdpSanitizer?.offersVoice(offered.toDescription()) == false) {
      _logger.warning(
        '__onCallSignalingEventIncoming: the offer has no voice codec the person enabled - '
        'declining with $_noUsableCodec (callId: ${event.callId})',
      );
      try {
        await _dispatchTerminationRequest(
          request: QueuedTerminationRequest(
            type: QueuedTerminationRequestType.decline,
            line: event.line,
            callId: event.callId,
            code: _noUsableCodec,
          ),
          source: '__onCallSignalingEventIncoming',
        ).timeout(const Duration(seconds: 1), onTimeout: () {});
      } catch (e, s) {
        callErrorReporter.handle(e, s, '__onCallSignalingEventIncoming no usable codec decline error');
      }
      final presented = state.retrieveActiveCall(event.callId);
      if (presented != null) {
        // It rang, so it leaves the trace of a call that rang: a row in the
        // recents and, unanswered, the missed-call notice.
        if (!presented.wasHungUp) {
          final ended = presented.copyWith(hungUpTime: clock.now());
          _addToRecents(ended);
          emit(state.copyWithMappedActiveCall(event.callId, (_) => ended));
          if (Platform.isAndroid && !ended.wasAccepted) {
            _onMissedCall(event.callId, ended.displayName ?? ended.handle.value);
          }
        }
        add(_ResetStateEvent.completeCall(event.callId, endReason: CallkeepEndCallReason.failed));
      }
      return;
    }

    final handle = CallkeepHandle.number(event.caller);

    if (event.jsep != null) {
      final waitingCall = state.retrieveActiveCall(event.callId);
      if (waitingCall != null && waitingCall.incomingOffer == null) {
        final s = waitingCall.processingStatus;
        if (s == CallProcessingStatus.incomingFromPush ||
            s == CallProcessingStatus.incomingSubmittedAnswer ||
            s == CallProcessingStatus.incomingPerformingStarted) {
          _logger.info(
            '__onCallSignalingEventIncoming: fast-pathing offer to awaiting push call — '
            'callId=${event.callId} status=$s',
          );
          // The offer wakes an answer that may already be waiting for it, and
          // the answer reads the media flags the moment it wakes - so the
          // call is applied here exactly as the incoming mutation queued
          // behind that answer will apply it, camera state included.
          emit(
            state.copyWithMappedActiveCall(
              event.callId,
              (call) => call.withIncomingOffer(event.jsep, line: event.line, remoteVideo: event.remoteVideo),
            ),
          );
        }
      }
    }

    final contactName = (await contactResolver.resolve(handle.value))?.maybeName;
    final displayName = contactName ?? (event.callerDisplayName?.isEmpty == true ? null : event.callerDisplayName);

    final activeCallWithSameId = state.retrieveActiveCall(event.callId);
    // Skip the "call to myself" check when the existing call was registered via push
    // with an undefined line (_kUndefinedLine). In that case the signaling event carries
    // the real line and should update the call rather than decline it.
    if (activeCallWithSameId != null &&
        activeCallWithSameId.line != _kUndefinedLine &&
        activeCallWithSameId.line != event.line) {
      _logger.info(
        '__onCallSignalingEventIncoming: received incoming call with existing callId but different line - callId: ${event.callId}, probably call to myself or transfer to myself',
      );
      try {
        await _dispatchTerminationRequest(
          request: QueuedTerminationRequest(
            type: QueuedTerminationRequestType.decline,
            line: event.line,
            callId: event.callId,
          ),
          source: '__onCallSignalingEventIncoming',
        );
      } catch (e, s) {
        callErrorReporter.handle(e, s, '__onCallSignalingEventIncoming declineRequest error');
      }
      return;
    }

    // Glare detection: check if there is an active outgoing call with the same caller which is not yet connected or disconnecting.
    // Typical useccase is when two devices with the same account are calling each other at the same time, e.g. by pressing "call" button in recents or notifications.
    final nonConnectedCallWithSameCaller = state.activeCalls
        .where(
          (call) =>
              call.handle.value == event.caller &&
              call.callId != event.callId &&
              call.direction == CallDirection.outgoing &&
              call.processingStatus != CallProcessingStatus.connected &&
              call.processingStatus != CallProcessingStatus.disconnecting,
        )
        .firstOrNull;

    if (nonConnectedCallWithSameCaller != null) {
      // Polite glare resolution: compare call IDs lexicographically so both sides independently
      // reach the same deterministic decision - exactly one device yields.
      // The side whose outgoing callId is lexicographically greater yields: it ends its outgoing
      // call and lets the incoming proceed. The other side declines the incoming and keeps its outgoing.
      final q = [nonConnectedCallWithSameCaller.callId, event.callId]..sort();
      final shouldYield = q.first == event.callId;
      _logger.info(
        '__onCallSignalingEventIncoming: glare detected - nonConnectedCallWithSameCaller.callId: ${nonConnectedCallWithSameCaller.callId}, event.callId: ${event.callId}, shouldYield: $shouldYield',
      );

      if (shouldYield) {
        _logger.info(
          '__onCallSignalingEventIncoming: glare detected - yielding, ending outgoing call '
          '(callId: ${nonConnectedCallWithSameCaller.callId}), letting incoming (${event.callId}) proceed',
        );
        add(CallControlEvent.ended(nonConnectedCallWithSameCaller.callId));
      }
    }

    add(
      _CallMutationEvent.signalingIncoming(
        line: event.line,
        callId: event.callId,
        caller: event.caller,
        callee: event.callee,
        callerDisplayName: displayName,
        referredBy: event.referredBy,
        replaceCallId: event.replaceCallId,
        isFocus: event.isFocus,
        jsep: event.jsep,
        remoteVideo: event.remoteVideo,
        offeredAt: event.offeredAt,
      ),
    );
  }

  // ringing - the tone start decision belongs to the ringback controller
  Future<void> __onCallSignalingEventRinging(_CallSignalingEventRinging event, Emitter<CallState> emit) async {
    // The controller waits a moment in case the network is about to send audio
    // of its own; a proceeding answer with a plain alerting code cuts the wait
    // short (see [__onCallSignalingEventProceeding]). The current state is
    // re-read when the wait is over - the call may have moved on, including the
    // trailing plain ringing some switches send after their early media.
    _ringback.ringing(event.callId);

    emit(
      state.copyWithMappedActiveCall(event.callId, (call) {
        return call.copyWith(processingStatus: CallProcessingStatus.outgoingRinging);
      }),
    );

    _maybeSendPendingMediaState(event.callId);
  }

  /// The SIP code of a provisional answer travels in its own event right behind
  /// the matching ringing one. A plain 180 says the network will not send audio
  /// of its own for now, so the wait started by the ringing handler is cut
  /// short and the tone plays right away; a 183 promises nothing yet - the
  /// wait for possible early media stays on.
  Future<void> __onCallSignalingEventProceeding(_CallSignalingEventProceeding event, Emitter<CallState> emit) async {
    switch (event.code) {
      case 180:
        _logger.info(
          '__onCallSignalingEventProceeding: 180 - no early media expected, '
          'starting the local ringback now (callId: ${event.callId})',
        );
        _ringback.startNow(event.callId);
      case 183:
        _logger.info(
          '__onCallSignalingEventProceeding: 183 - early media may follow, '
          'keeping the local ringback on hold (callId: ${event.callId})',
        );
      default:
        _logger.info(
          '__onCallSignalingEventProceeding: ${event.code} - not a ringing indication, '
          'the local ringback is left as is (callId: ${event.callId})',
        );
    }
  }

  /// Best-effort informational signal so the remote side can reflect the
  /// camera state without SDP renegotiation - the only channel that works
  /// while the call is still ringing.
  void _sendMediaState(ActiveCall call, {required bool video}) {
    // An older core does not know the peer_message request and would tear down
    // the whole signaling socket (code 4600) in response, so skip the signal
    // entirely when the core does not advertise support.
    if (!capabilities.isPeerMessageEnabled) {
      _logger.fine('_sendMediaState: skipped (core does not support peer_message) for call ${call.callId}');
      return;
    }

    final transaction = WebtritSignalingClient.generateTransactionId();
    _callSignaling
        .execute(
          MediaStatePeerMessageRequest(transaction: transaction, line: call.line, callId: call.callId, video: video),
        )
        ?.catchError((Object e) => _logger.info('_sendMediaState: $e'));
  }

  /// A media_state sent before the first provisional response is rejected
  /// upstream (no early dialog to route it yet), so once 180/183 arrives
  /// re-send the current camera state. Covers both directions: camera turned
  /// off on a video call and a video track added to an audio call. Idempotent
  /// payload, so repeating the offer's own state is harmless.
  void _maybeSendPendingMediaState(String callId) {
    final call = state.retrieveActiveCall(callId);
    if (call == null || call.wasAccepted) return;

    final videoTrack = call.localStream?.getVideoTracks().firstOrNull;
    if (videoTrack != null) {
      _sendMediaState(call, video: videoTrack.enabled);
    }
  }

  /// Early media: the remote side sends audio before the call is answered -
  /// a network ringback, an announcement, an IVR prompt.
  ///
  /// The gateway raises this only for a provisional answer that CARRIES A
  /// SESSION DESCRIPTION (a 183, or a 180 that comes with one); the same codes
  /// without a description arrive as plain ringing instead, and other
  /// provisional answers never reach the app at all. So the code itself does
  /// not matter here - the description is the whole signal.
  ///
  /// Applying it wires the remote audio up, which is also what puts the app's
  /// own tone away for the rest of the call setup. A repeat of the same
  /// description arrives without one (the gateway sends it once per call), and
  /// is simply ignored - the call already knows it has network audio.
  Future<void> __onCallSignalingEventProgress(_CallSignalingEventProgress event, Emitter<CallState> emit) async {
    // Wiring the remote audio up takes a moment (the peer connection may still
    // be under construction), and the tone must not start during that window -
    // yet it must come back if the wiring fails, or the caller would be left in
    // total silence. So the pending start is held here and re-armed on failure,
    // while the tone itself is silenced only once the audio is really in place.
    _ringback.holdPending(event.callId);

    final jsep = event.jsep;
    if (jsep != null) {
      final peerConnection = await _callPeerConnectionManager.retrieve(event.callId);
      if (peerConnection == null) {
        _logger.warning('__onCallSignalingEventProgress: peerConnection is null - most likely some permissions issue');
        _ringback.ringing(event.callId);
      } else {
        final remoteDescription = jsep.toDescription();
        sdpSanitizer?.apply(remoteDescription);
        _logger.infoPretty(remoteDescription.sdp, tag: '__onCallSignalingEventProgress remoteDescription');
        try {
          await peerConnection.setRemoteDescription(remoteDescription);
          emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(earlyMedia: true)));
          await _ringback.stop(event.callId);
        } catch (e, stackTrace) {
          callErrorReporter.handle(e, stackTrace, '__onCallSignalingEventProgress');
          _ringback.ringing(event.callId);
        }
      }
    } else {
      _logger.warning('__onCallSignalingEventProgress: jsep must not be null');
      _ringback.ringing(event.callId);
    }

    _maybeSendPendingMediaState(event.callId);
  }

  /// Informational media state from the remote side (e.g. the caller turned
  /// the camera off while this incoming call is still ringing). Carries no
  /// SDP, so no renegotiation is involved - only the video flag and the
  /// native call UI are updated.
  /// The other party of this call says the host has muted it for the room,
  /// or lifted that. Recorded on the call and shown; nothing else follows
  /// from it - see [ActiveCall.peerReportedConferenceMute] for why it is a
  /// claim rather than this client's own state.
  Future<void> __onCallSignalingEventPeerConferenceMute(
    _CallSignalingEventPeerConferenceMute event,
    Emitter<CallState> emit,
  ) async {
    if (state.retrieveActiveCall(event.callId) == null) return;
    emit(
      state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(peerReportedConferenceMute: event.muted)),
    );
  }

  /// The other party of this call says they have stepped aside from the room
  /// they host, or come back. Recorded on that call as their claim; see
  /// [ActiveCall.peerReportedConferenceHostAway].
  Future<void> __onCallSignalingEventPeerConferenceHostAway(
    _CallSignalingEventPeerConferenceHostAway event,
    Emitter<CallState> emit,
  ) async {
    if (state.retrieveActiveCall(event.callId) == null) return;
    emit(
      state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(peerReportedConferenceHostAway: event.away)),
    );
  }

  Future<void> __onCallSignalingEventPeerMediaState(
    _CallSignalingEventPeerMediaState event,
    Emitter<CallState> emit,
  ) async {
    final activeCall = state.retrieveActiveCall(event.callId);
    if (activeCall == null) return;

    final video = event.video;

    if (!activeCall.isIncoming) {
      _logger.info('__onCallSignalingEventPeerMediaState: ignoring for ${activeCall.direction.name}');
      return;
    }

    if (activeCall.wasAccepted) {
      // In-call: only the remote camera state changes. The negotiated track
      // keeps flowing (soft mute = black frames), so without this flag the UI
      // would keep presenting a video call; `video` stays untouched - it is
      // the LOCAL camera intent.
      emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(remoteCameraEnabled: video)));
      return;
    }

    // Pre-answer: the flag drives both the incoming-call UI and the answer
    // default (a call downgraded to audio is answered as an audio call).
    emit(
      state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(video: video, remoteCameraEnabled: video)),
    );
    await callkeep.reportUpdateCall(event.callId, hasVideo: video);
  }

  /// Event fired when the call is accepted by any! user or call update request aplied.
  /// main cases:
  /// as call connected event after [__onCallPerformEventAnswered] or [__onCallPerformEventStarted]
  /// or as acknowledge of [UpdateRequest] with new jsep.
  Future<void> __onCallSignalingEventAccepted(_CallSignalingEventAccepted event, Emitter<CallState> emit) async {
    final call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    // The mutation below may sit behind other queued mutations, and until it
    // runs the call still looks unanswered - silence the tone right here so it
    // cannot start over an already connected conversation.
    _ringback.stopUnawaited(event.callId);

    add(_CallMutationEvent.signalingAccepted(callId: event.callId, jsep: event.jsep));
  }

  Future<void> __onCallSignalingEventHangup(_CallSignalingEventHangup event, Emitter<CallState> emit) async {
    final code = SignalingResponseCode.values.byCode(event.code);
    final call = state.retrieveActiveCall(event.callId);
    _logger.info(
      '__onCallSignalingEventHangup callId=${event.callId} '
      'code=${event.code}(${code?.name}) reason="${event.reason}" cause=${event.cause} '
      'serviceUnreachable=${event.serviceUnreachable} '
      'direction=${call?.direction.name} status=${call?.processingStatus.name}',
    );

    // The server confirms a termination this side asked for with a hangup:
    // the queued request has done its work and is not replayed. Whether it
    // was the user's decline is read before it goes: the end reported for a
    // call already gone from state says so (declinedByUser).
    final queued = queuedTerminationRequestsRepository.getAll;

    // A call this side refused with a code of its own (488 for an offer with
    // no usable codec) is ended by the server with that code: the hangup only
    // confirms the refusal, and reported it would show the person a failed
    // call for one that never rang.
    final ownRefusal = queued.values.any(
      (r) => r.callId == event.callId && r.type == QueuedTerminationRequestType.decline && r.code == event.code,
    );
    if (!ownRefusal) {
      callErrorReporter.handle(
        CallHangup(
          callId: event.callId,
          code: event.code,
          reason: event.reason,
          cause: CallRefusalCause.named(event.cause),
          serviceUnreachable: event.serviceUnreachable,
          call: call,
        ),
        null,
        '__onCallSignalingEventHangup',
      );
    }

    final declinedByUser = queued.values.any((r) => r.callId == event.callId && r.declinedByUser);
    for (final request in queued.values) {
      if (request.callId == event.callId) queuedTerminationRequestsRepository.remove(request);
    }
    _renegotiationCoordinator.callEnding(event.callId);
    add(
      _CallMutationEvent.signalingHangup(
        callId: event.callId,
        code: event.code,
        reason: event.reason,
        wasHeld: call != null,
        declinedByUser: declinedByUser,
      ),
    );
  }

  Future<void> __onCallSignalingEventCallUpdating(
    _CallSignalingEventCallUpdating event,
    Emitter<CallState> emit,
  ) async {
    var accepted = false;
    try {
      accepted = await _acceptCallUpdate(event, emit);
    } finally {
      if (accepted) {
        _logger.info('__onCallSignalingEventCallUpdating: update of call ${event.callId} passed on to be answered');
      } else {
        // Dropped or failed before the mutation that answers it was queued:
        // the attempt ends here, the second stage will not see it.
        _logger.warning('__onCallSignalingEventCallUpdating: update of call ${event.callId} dropped');
        _endUpdateAttempt(event.attempt, CallUpdateAnswer.notSent);
      }
    }
  }

  /// Marks the call as updating and queues the mutation that answers the
  /// update. False when the update is dropped instead.
  Future<bool> _acceptCallUpdate(_CallSignalingEventCallUpdating event, Emitter<CallState> emit) async {
    final handle = CallkeepHandle.number(event.caller);
    final contactName = (await contactResolver.resolve(handle.value))?.maybeName;
    final displayName = contactName ?? event.callerDisplayName;

    final activeCall = state.retrieveActiveCall(event.callId)!;

    if (activeCall.processingStatus == CallProcessingStatus.disconnecting) {
      _logger.warning(
        '__onCallSignalingEventCallUpdating: ignoring call update for callId ${event.callId} because call is disconnecting',
      );
      return false;
    }

    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(
          handle: handle,
          displayName: displayName ?? activeCall.displayName,
          // Do NOT update `video` here from remote SDP. `video` tracks local camera
          // intent (user-controlled). Setting it from the remote offer causes a
          // transient isCameraActive=true flash when a disabled policy-applier track
          // already exists in localStream. The mutation handler resets video if needed.
          updating: true,
        );
      }),
    );

    add(
      _CallMutationEvent.signalingCallUpdating(
        callId: event.callId,
        caller: event.caller,
        callee: event.callee,
        callerDisplayName: displayName,
        jsep: event.jsep,
        attempt: event.attempt,
      ),
    );
    return true;
  }

  Future<void> __onCallSignalingEventUpdating(_CallSignalingEventUpdating event, Emitter<CallState> emit) async {
    // intercepted right inside [_CallMutationEvent.signalingCallUpdating] [__onMutationRenegotiate] call after [UpdateRequest] executed
  }

  Future<void> __onCallSignalingEventUpdated(_CallSignalingEventUpdated event, Emitter<CallState> emit) async {
    // intercepted right inside [_CallMutationEvent.signalingCallUpdating] [__onMutationRenegotiate] call after [UpdateRequest] executed
  }

  /// Queued behind the offer it refuses, as the answer it stands for would be.
  Future<void> __onCallSignalingEventDeclining(_CallSignalingEventDeclining event, Emitter<CallState> emit) async {
    if (state.retrieveActiveCall(event.callId) == null) return;
    add(_CallMutationEvent.signalingDeclined(callId: event.callId, code: event.code));
  }

  Future<void> __onCallSignalingEventTransfer(_CallSignalingEventTransfer event, Emitter<CallState> emit) async {
    final replaceCallId = event.replaceCallId;
    final referredBy = event.referredBy;
    final referId = event.referId;
    final referTo = event.referTo;

    // If replaceCallId exists, it means that the REFER request for attended transfer
    if (replaceCallId != null && referredBy != null) {
      // Find the active call that is should be replaced
      final callToReplace = state.retrieveActiveCall(replaceCallId);
      if (callToReplace == null) return;

      // Update call with confirmation request state
      final transfer = Transfer.attendedTransferConfirmationRequested(
        referId: referId,
        referTo: referTo,
        referredBy: referredBy,
      );
      final callUpdate = callToReplace.copyWith(transfer: transfer);
      emit(state.copyWithMappedActiveCall(replaceCallId, (_) => callUpdate));
    }
  }

  Future<void> __onCallSignalingEventTransfering(_CallSignalingEventTransferring event, Emitter<CallState> emit) async {
    final call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    final prev = call.transfer;
    final transfer = Transfer.transfering(
      fromAttendedTransfer: prev is AttendedTransferTransferSubmitted,
      fromBlindTransfer: prev is BlindTransferTransferSubmitted,
      toNumber: prev is BlindTransferTransferSubmitted ? prev.toNumber : null,
    );

    final callUpdate = call.copyWith(transfer: transfer);
    emit(state.copyWithMappedActiveCall(event.callId, (_) => callUpdate));
  }

  /// The transfer completed - the backend hangs up both of the transferor's
  /// legs right after this, so there is nothing to roll back here. Clears
  /// the transient [Transfer] state defensively in case that hangup is
  /// delayed, so the UI never gets stuck showing "Transferring...".
  Future<void> __onCallSignalingEventTransferAccepted(
    _CallSignalingEventTransferAccepted event,
    Emitter<CallState> emit,
  ) async {
    final call = state.retrieveActiveCall(event.callId);
    if (call == null || call.transfer == null) return;

    emit(state.copyWithMappedActiveCall(event.callId, (activeCall) => activeCall.copyWith(transfer: null)));
  }

  /// The backend rejected the transfer (e.g. a self-referential REFER, or the
  /// consultation party is unreachable). Unlike [TransferringEvent] the call
  /// is NOT hung up automatically, so roll back the transient [Transfer]
  /// state, un-hold the call so the user can keep talking or retry, and
  /// surface a notification - mirroring how [ReferFailed] already recovers a
  /// blind transfer rejected mid-flight.
  Future<void> __onCallSignalingEventTransferFailed(
    _CallSignalingEventTransferFailed event,
    Emitter<CallState> emit,
  ) async {
    final call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    _logger.warning('__onCallSignalingEventTransferFailed: transfer failed (code=${event.code}) for ${event.callId}');

    emit(state.copyWithMappedActiveCall(event.callId, (activeCall) => activeCall.copyWith(transfer: null)));
    await callkeep.setHeld(event.callId, onHold: false);
    // The wording ("Transfer failed, returning to active call") is generic
    // enough for both flavors - `transfer_failed` fires the same way for
    // blind and attended transfer, and a dedicated notification/l10n key
    // isn't worth it just to rename this for the attended case.
    submitNotification(BlindTransferFailedNotification());
  }

  Future<void> __onGlobalEventNumberPresenceUpdate(
    _GlobalEventNumberPresenceUpdate event,
    Emitter<CallState> emit,
  ) async {
    _logger.fine('_GlobalEventNumberPresenceUpdate: $event');
    await _assignNumberPresence(event.number, event.presenceInfo);
  }

  Future<void> __onGlobalEventNumberDialogsUpdate(
    _GlobalEventNumberDialogsUpdate event,
    Emitter<CallState> emit,
  ) async {
    _logger.fine('_GlobalEventNumberDialogsUpdate: $event');
    await _assignNumberDialogs(event.number, event.dialogInfos);
  }

  Future<void> __onCallSignalingEventNotifyRefer(_CallSignalingEventNotifyRefer event, Emitter<CallState> emit) async {
    _logger.fine('_CallSignalingEventNotifyRefer: $event');
    if (event.subscriptionState != SubscriptionState.terminated) return;

    switch (event.state) {
      case ReferAccepted():
        if (state.activeCalls.any((it) => it.callId == event.callId)) {
          add(CallControlEvent.ended(event.callId));
        } else {
          _logger.fine('__onCallSignalingEventNotifyRefer: ReferAccepted for unknown call ${event.callId}, ignoring');
        }
      case ReferFailed():
        final callId = event.callId;
        if (state.activeCalls.any((it) => it.callId == callId)) {
          _logger.warning(
            '__onCallSignalingEventNotifyRefer: transfer failed (${event.state}), restoring call $callId',
          );
          emit(state.copyWithMappedActiveCall(callId, (activeCall) => activeCall.copyWith(transfer: null)));
          await callkeep.setHeld(callId, onHold: false);
          submitNotification(BlindTransferFailedNotification());
        }
      case ReferProvisional():
        break;
    }
  }

  Future<void> __onCallSignalingEventNotifyUnknown(
    _CallSignalingEventNotifyUnknown event,
    Emitter<CallState> emit,
  ) async {
    _logger.fine('_CallSignalingEventNotifyUnknown: $event');
  }

  Future<void> __onCallSignalingEventRegistration(
    _CallSignalingEventRegistration event,
    Emitter<CallState> emit,
  ) async {
    final registration = Registration(
      status: event.status,
      code: event.code,
      reason: event.reason,
      serviceUnreachable: event.serviceUnreachable,
    );
    add(_RegistrationChange(registration: registration));
  }

  Future<void> __onCallSignalingEventCallError(_CallSignalingEventCallError event, Emitter<CallState> emit) async {
    _logger.warning('_CallSignalingEventCallError: $event');
  }

  // processing call control events

  Future<void> _onCallControlEvent(CallControlEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _CallControlEventStarted() => __onCallControlEventStarted(event, emit),
      _CallControlEventCallSelected() => __onCallControlEventCallSelected(event, emit),
      _CallControlEventConversationSwitched() => __onCallControlEventConversationSwitched(event, emit),
      _CallControlEventAnswered() => __onCallControlEventAnswered(event, emit),
      _CallControlEventAnsweredEndingOthers() => __onCallControlEventAnsweredEndingOthers(event, emit),
      _CallControlEventAnsweredHoldingOthers() => __onCallControlEventAnsweredHoldingOthers(event, emit),
      _CallControlEventResumedHoldingOthers() => __onCallControlEventResumedHoldingOthers(event, emit),
      _CallControlEventEnded() => __onCallControlEventEnded(event, emit),
      _CallControlEventSetHeld() => __onCallControlEventSetHeld(event, emit),
      _CallControlEventSetMuted() => __onCallControlEventSetMuted(event, emit),
      _CallControlEventSentDTMF() => __onCallControlEventSentDTMF(event, emit),
      _CallControlEventCameraSwitched() => _onCallControlEventCameraSwitched(event, emit),
      _CallControlEventCameraEnabled() => _onCallControlEventCameraEnabled(event, emit),
      _CallControlEventScreenShareStarted() => _onCallControlEventScreenShareStarted(event, emit),
      _CallControlEventScreenShareStopped() => _onCallControlEventScreenShareStopped(event, emit),
      _CallControlEventAudioDeviceSet() => _onCallControlEventAudioDeviceSet(event, emit),
      _CallControlEventFailureApproved() => _onCallControlEventFailureApproved(event, emit),
      _CallControlEventBlindTransferInitiated() => _onCallControlEventBlindTransferInitiated(event, emit),
      _CallControlEventBlindTransferSubmitted() => _onCallControlEventBlindTransferSubmitted(event, emit),
      _CallControlEventAttendedTransferSubmitted() => _onCallControlEventAttendedTransferSubmitted(event, emit),
      _CallControlEventAttendedRequestApproved() => _onCallControlEventAttendedRequestApproved(event, emit),
      _CallControlEventAttendedRequestDeclined() => _onCallControlEventAttendedRequestDeclined(event, emit),
      _CallControlEventMerged() => __onCallControlEventMerged(event, emit),
      _CallControlEventConferenceAdded() => __onCallControlEventConferenceAdded(event, emit),
      _CallControlEventConferenceParticipantMuted() => __onCallControlEventConferenceParticipantMuted(event, emit),
      _CallControlEventConferenceSelfMuted() => __onCallControlEventConferenceSelfMuted(event, emit),
      _CallControlEventConferenceCameraEnabled() => _room.video.setCamera(event.enabled),
      _CallControlEventConferenceCameraSwitched() => _room.video.switchCamera(),
      _CallControlEventConferenceEnded() => __onCallControlEventConferenceEnded(event, emit),
      _CallControlEventAttendedTransferCallPlaced() => __onCallControlEventAttendedTransferCallPlaced(event, emit),
      _CallControlEventLinkedCallPickingStarted() => __onCallControlEventLinkedCallPickingStarted(event, emit),
      _CallControlEventParticipantCallPlaced() => __onCallControlEventParticipantCallPlaced(event, emit),
    };
  }

  // Outgoing-call pipeline:
  //
  //   CallControlEvent.started
  //     -> _CallMutationEvent.controlStart        (sequential mutation queue)
  //         -> callkeep.startCall                 (native call UI opens)
  //             -> _CallPerformEvent.started      (callkeep delegate)
  //                 -> _CallMutationEvent.performStart -> SIP INVITE
  //
  // Each arrow may park the call as `outgoingConnectingToSignaling` while we
  // wait for handshake + registration + linesCount (see
  // `_shouldExitOutgoingSignalingWait`). The two decision points are:
  //   - `resolveOutgoingFromNumber` (injected callback - SIP `from`)
  //   - `state.pickOutgoingMainLine` (initial line at mutation time; the
  //     parked call's real line is later picked via `state.retrieveIdleLine`
  //     once the wait completes in `__onCallPerformEventStarted`)

  Future<void> __onCallControlEventStarted(_CallControlEventStarted event, Emitter<CallState> emit) async {
    // WT-1554: do NOT reject here when not registered. The downstream
    // [__onCallPerformEventStarted] path handles signaling/registration wait
    // and surfaces the appropriate notifications after the timeout.
    //
    // A pull (Replaces) takes over a dialog of the account's own identity, so it
    // goes out without a `from`: a caller ID picked for the destination would make
    // the server place it as a separate call from that number, which carries no
    // Replaces and rings the other party instead of moving the call here.
    final replaces = event.replaces;
    final fromNumber = replaces != null ? null : resolveOutgoingFromNumber(event.fromNumber, event.handle.value);

    add(
      _CallMutationEvent.controlStart(
        handle: event.handle,
        video: event.video,
        displayName: event.displayName,
        fromNumber: fromNumber,
        fromReplaces: replaces,
      ),
    );
  }

  /// Focuses a call in the list-based call screen. Pure UI selection: clamps to
  /// a live call via [CallState.copyWithSelectedCall] (no media side effects).
  Future<void> __onCallControlEventCallSelected(_CallControlEventCallSelected event, Emitter<CallState> emit) async {
    emit(state.copyWithSelectedCall(event.callId));
  }

  /// Moves the user between the two conversations a room's screen shows: the
  /// room and a call outside it.
  ///
  /// A tap there cannot mean selection alone. The room stands aside for a live
  /// call outside it, so a row that only took the focus would hand the user
  /// controls for a conference that is still silent - which is what the screen
  /// looked like before this existed: the way back was to press Hold on the
  /// other call and know that it meant "return to the conference".
  ///
  /// So the tap does what it reads as: the conversation asked for is resumed and
  /// the one left behind is held, and the room's own audio follows from
  /// [CallState.conferenceMustPark] without being commanded here. Without a
  /// room there is only one conversation and a tap stays a selection.
  ///
  /// It commands the hold and nothing else. The focus is not moved here: it is
  /// read off the audio by [CallState.focusedCall], so a hold the server refuses
  /// leaves the grid on the conversation that is still audible instead of on a
  /// silent one. Nor is the settled state asked whether the switch is needed - a
  /// tap arriving while the previous one is still in flight would read the state
  /// it has not changed yet and do nothing, leaving the user on the conversation
  /// they just left. What the last tap asked for is kept in
  /// [_conversationSwitchInFlight]; the requests are ordered by the mutation
  /// queue, so the tap that came last is the one that settles last.
  Future<void> __onCallControlEventConversationSwitched(
    _CallControlEventConversationSwitched event,
    Emitter<CallState> emit,
  ) async {
    if (!state.conference.isPresent) {
      add(CallControlEvent.callSelected(event.callId));
      return;
    }
    final switchInFlight = _conversationSwitchInFlight;
    if (state.conference.isLeg(event.callId)) {
      const switchToRoom = ConversationTarget.room();
      if (switchInFlight == switchToRoom) return;
      // What keeps the room aside is a call outside it that is heard - the live
      // ones, and one an unsettled switch is in the middle of resuming.
      final callIdsToHold = <String>{
        for (final call in state.liveCallsOutsideRoom) call.callId,
        if (switchInFlight?.callId != null) switchInFlight!.callId!,
      };
      // Nothing outside the room is heard, so the room already is in use.
      if (callIdsToHold.isEmpty) return;
      _conversationSwitchInFlight = switchToRoom;
      for (final callId in callIdsToHold) {
        add(CallControlEvent.setHeld(callId, true));
      }
      return;
    }
    final outsideCall = state.retrieveActiveCall(event.callId);
    if (outsideCall == null) return;
    final switchToOutsideCall = ConversationTarget.outside(event.callId);
    if (switchInFlight == switchToOutsideCall) return;
    // Live with nothing in flight: that call already is the conversation - unless
    // the room released it and a refused hold left it live but silent, which only
    // a resume ends and only this tap can ask for.
    final heldBack = outsideCall.held || outsideCall.transition == CallTransition.releasedFromRoom;
    if (switchInFlight == null && !heldBack) return;
    _conversationSwitchInFlight = switchToOutsideCall;
    // Resuming it is what parks the room, and the existing plan holds whatever
    // else is live - the legs are not among them.
    add(CallControlEvent.resumedHoldingOthers(event.callId));
  }

  // Combined-action intents. Each re-dispatches the ordered primitive events
  // produced by the pure plans on [CallControlEvent]; state only supplies the
  // other-call ids ([CallState.otherCallIds]). This replaces the per-call loops
  // the call screen used to synthesize itself. The primitives go through the
  // same sequential CallControlEvent queue as before, so semantics are
  // unchanged.

  /// "End & Answer": ends every other active call, then answers [event.callId].
  Future<void> __onCallControlEventAnsweredEndingOthers(
    _CallControlEventAnsweredEndingOthers event,
    Emitter<CallState> emit,
  ) async {
    CallControlEvent.answerEndingOthersPlan(event.callId, state.otherCallIds(event.callId)).forEach(add);
  }

  /// "Hold & Answer": holds every other active call, then answers [event.callId].
  Future<void> __onCallControlEventAnsweredHoldingOthers(
    _CallControlEventAnsweredHoldingOthers event,
    Emitter<CallState> emit,
  ) async {
    CallControlEvent.answerHoldingOthersPlan(event.callId, state.otherCallIds(event.callId)).forEach(add);
  }

  /// Resume on a held focus: holds the other live calls, then resumes
  /// [event.callId], so exactly one call stays live.
  Future<void> __onCallControlEventResumedHoldingOthers(
    _CallControlEventResumedHoldingOthers event,
    Emitter<CallState> emit,
  ) async {
    CallControlEvent.resumeHoldingOthersPlan(event.callId, state.otherCallIdsToHold(event.callId)).forEach(add);
  }

  /// Submitting the answer intent to system when answer button is pressed from app ui
  ///
  /// quick shortcut:
  /// call placed in [__onCallSignalingEventIncoming] or [__onCallPushEventIncoming]
  /// continues in [__onCallPerformEventAnswered]
  Future<void> __onCallControlEventAnswered(_CallControlEventAnswered event, Emitter<CallState> emit) async {
    final call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    // Prevents event doubling and race conditions
    // Upd (mutations sequence introdce) - TODO maybe use transformer to drop _CallMutationEvent.controlAnswer with same callid
    final canSubmitAnswer = switch (call.processingStatus) {
      CallProcessingStatus.incomingFromPush => true,
      CallProcessingStatus.incomingFromOffer => true,
      _ => false,
    };

    if (canSubmitAnswer == false) {
      _logger.info('__onCallControlEventAnswered: skipping due to stale status: ${call.processingStatus}');
      return;
    }

    emit(
      state.copyWithMappedActiveCall(
        event.callId,
        (call) => call.copyWith(processingStatus: CallProcessingStatus.incomingSubmittedAnswer),
      ),
    );

    add(_CallMutationEvent.controlAnswer(event.callId));
  }

  Future<void> __onCallControlEventEnded(_CallControlEventEnded event, Emitter<CallState> emit) async {
    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(processingStatus: CallProcessingStatus.disconnecting);
      }),
    );
    // The person ending the linked call is giving up on it, whichever control
    // they used, and nothing about it needs telling them.
    _recordLinkedCallFailure(event.callId, LinkedCallFailure.cancelled, emit);

    _renegotiationCoordinator.callEnding(event.callId);
    add(_CallMutationEvent.controlEnd(event.callId, event.endedBy));
  }

  Future<void> __onCallControlEventSetHeld(_CallControlEventSetHeld event, Emitter<CallState> emit) async {
    if (event.onHold) _renegotiationCoordinator.cancelPullResume(event.callId);
    add(_CallMutationEvent.controlSetHeld(event.callId, event.onHold));
  }

  Future<void> __onCallControlEventSetMuted(_CallControlEventSetMuted event, Emitter<CallState> emit) async {
    add(_CallMutationEvent.controlSetMuted(event.callId, event.muted));
  }

  Future<void> __onCallControlEventSentDTMF(_CallControlEventSentDTMF event, Emitter<CallState> emit) async {
    add(_CallMutationEvent.controlSendDTMF(event.callId, event.key));
  }

  Future<void> __onCallControlEventAttendedTransferCallPlaced(
    _CallControlEventAttendedTransferCallPlaced event,
    Emitter<CallState> emit,
  ) async {
    add(
      _CallMutationEvent.controlLink(
        anchorCallId: event.anchorCallId,
        handle: CallkeepHandle.number(event.number),
        displayName: event.displayName,
        purpose: LinkedCallPurpose.attendedTransfer,
      ),
    );
  }

  Future<void> __onCallControlEventLinkedCallPickingStarted(
    _CallControlEventLinkedCallPickingStarted event,
    Emitter<CallState> emit,
  ) async {
    emit(state.copyWith(minimized: true));
  }

  Future<void> __onCallControlEventParticipantCallPlaced(
    _CallControlEventParticipantCallPlaced event,
    Emitter<CallState> emit,
  ) async {
    add(
      _CallMutationEvent.controlLink(
        anchorCallId: event.anchorCallId,
        handle: CallkeepHandle.number(event.number),
        displayName: event.displayName,
        purpose: LinkedCallPurpose.join,
      ),
    );
  }

  Future<void> __onCallControlEventMerged(_CallControlEventMerged event, Emitter<CallState> emit) async {
    add(_CallMutationEvent.controlMerge(event.callIds));
  }

  Future<void> __onCallControlEventConferenceAdded(
    _CallControlEventConferenceAdded event,
    Emitter<CallState> emit,
  ) async {
    add(_CallMutationEvent.controlConferenceAdd(event.callId));
  }

  Future<void> __onCallControlEventConferenceParticipantMuted(
    _CallControlEventConferenceParticipantMuted event,
    Emitter<CallState> emit,
  ) async {
    add(_CallMutationEvent.controlConferenceMute(event.callId, event.muted));
  }

  Future<void> __onCallControlEventConferenceSelfMuted(
    _CallControlEventConferenceSelfMuted event,
    Emitter<CallState> emit,
  ) async {
    add(_CallMutationEvent.controlConferenceSelfMute(event.muted));
  }

  Future<void> __onCallControlEventConferenceEnded(
    _CallControlEventConferenceEnded event,
    Emitter<CallState> emit,
  ) async {
    add(_CallMutationEvent.controlConferenceEnd(event.endedBy));
  }

  Future<void> _onCallControlEventCameraSwitched(_CallControlEventCameraSwitched event, Emitter<CallState> emit) async {
    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(frontCamera: null);
      }),
    );
    add(_CallMutationEvent.controlSwitchCamera(event.callId));
  }

  Future<void> _onCallControlEventCameraEnabled(_CallControlEventCameraEnabled event, Emitter<CallState> emit) async {
    // The screen holds the call's video sender while it is shared, and the camera is let go; the
    // camera would fight the screen for the sender. The screen's control is disabled then
    // (CallActionAvailability, from the same share), and this keeps any other path out.
    if (_screenShare.holdsCallSender(event.callId)) {
      _logger.info('cameraEnabled: ${event.callId} shares its screen, the camera is left as it is');
      return;
    }
    add(_CallMutationEvent.controlSetCameraEnabled(event.callId, event.enabled));
  }

  Future<void> _onCallControlEventAudioDeviceSet(_CallControlEventAudioDeviceSet event, Emitter<CallState> emit) async {
    await state.performOnActiveCall(event.callId, (activeCall) async {
      // Where the route in use is reported back after every request, the device asked for is
      // shown at once: the switch itself takes the system about 0.4 s. It is kept apart from the
      // route in use and gives way to the first report that comes after the request is over.
      final request = _mediaManager.reportsRouteAfterEveryRequest ? AudioDeviceRequest(event.device) : null;
      if (request != null) emit(state.copyWith(audioDeviceRequest: request));
      try {
        await _mediaManager.setDevice(event.callId, event.device, hasVideo: activeCall.video);
      } finally {
        if (request != null && !isClosed) {
          // A newer request has taken this one's place: its own end settles it.
          if (identical(state.audioDeviceRequest, request)) {
            emit(state.copyWith(audioDeviceRequest: request.asApplied()));
          }
          // The plugin reports after its speaker call, which is not always the last one of a
          // request, and not at all after one that threw: the route is read once more.
          add(const _NavigatorMediaDevicesChange());
        }
      }
    });
  }

  Future<void> _onCallControlEventFailureApproved(
    _CallControlEventFailureApproved event,
    Emitter<CallState> emit,
  ) async {
    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(failure: null);
      }),
    );
  }

  Future<void> _onCallControlEventBlindTransferInitiated(
    _CallControlEventBlindTransferInitiated event,
    Emitter<CallState> emit,
  ) async {
    var newState = state.copyWith(minimized: true);

    newState = newState.copyWithMappedActiveCall(event.callId, (activeCall) {
      return activeCall.copyWith(transfer: const Transfer.blindTransferInitiated());
    });

    emit(newState);

    // Hendgehog been there and removed putting on hold
    // He knows it was nessacery for first implementation of attended! transfer when our code can't auto hold on new call creation
    // but now we have it and hold at the start of the attended transfer removed too
    //
    // The question is why it was added there (blind transter) also, because it cause race conditions
    // Attentioin: if you wanna bring it back, consider to prevent race condition (WT-1399) beetween holding and submitting refer (e.g fast initiating above recents tab and click on user)
  }

  Future<void> _onCallControlEventBlindTransferSubmitted(
    _CallControlEventBlindTransferSubmitted event,
    Emitter<CallState> emit,
  ) async {
    final activeCallBlindTransferInitiated = state.activeCalls.blindTransferInitiated;
    final currentCall = state.activeCalls.current;

    final line = activeCallBlindTransferInitiated?.line ?? currentCall.line;
    final callId = activeCallBlindTransferInitiated?.callId ?? currentCall.callId;

    add(_CallMutationEvent.controlBlindTransfer(callId, line: line, number: event.number));
  }

  Future<void> _onCallControlEventAttendedTransferSubmitted(
    _CallControlEventAttendedTransferSubmitted event,
    Emitter<CallState> emit,
  ) async {
    add(_CallMutationEvent.controlAttendedTransfer(referorCall: event.referorCall, replaceCall: event.replaceCall));
  }

  Future<void> _onCallControlEventAttendedRequestApproved(
    _CallControlEventAttendedRequestApproved event,
    Emitter<CallState> emit,
  ) async {
    add(_CallMutationEvent.controlAttendedApprove(referId: event.referId, referTo: event.referTo));
  }

  Future<void> _onCallControlEventAttendedRequestDeclined(
    _CallControlEventAttendedRequestDeclined event,
    Emitter<CallState> emit,
  ) async {
    final call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    add(_CallMutationEvent.controlAttendedDecline(callId: event.callId, referId: event.referId));
  }

  // processing call perform events

  /// Returns true when [__onCallPerformEventStarted] should stop waiting for
  /// signaling readiness.
  ///
  /// Exits as soon as the handshake and signaling are established, the SIP
  /// REGISTER has been accepted (WT-1554) AND the line config has arrived
  /// (linesCount > 0 - so a cold-start outgoing call that parked before the
  /// handshake only proceeds once a line is actually known).
  ///
  /// Also exits fast when registration has definitively failed, so a known-bad
  /// state does not block the call for the full [kOutgoingCallSignalingWaitTimeout].
  ///
  /// Finally exits when the call leaves
  /// [CallProcessingStatus.outgoingConnectingToSignaling] - for example because
  /// the user pressed hangup (status -> disconnecting) or another code path
  /// removed the call entirely.
  bool _shouldExitOutgoingSignalingWait(CallState next, String callId) {
    if (next.isReadyForOutgoingCall) {
      _logger.info('outgoing signaling wait: ready for outgoing call (callId=$callId)');
      return true;
    }
    final registration = next.callServiceState.registration;
    if (registration?.status.isFailed == true) {
      _logger.info(
        'outgoing signaling wait: registration failed - code=${registration?.code} '
        'reason="${registration?.reason}" (callId=$callId)',
      );
      return true;
    }
    final call = next.retrieveActiveCall(callId);
    if (call == null || call.processingStatus != CallProcessingStatus.outgoingConnectingToSignaling) {
      _logger.info(
        'outgoing signaling wait: call escaped wait '
        '(callId=$callId, present=${call != null}, processingStatus=${call?.processingStatus.name})',
      );
      return true;
    }
    return false;
  }

  Future<void> _onCallPerformEvent(_CallPerformEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _CallPerformEventStarted() => __onCallPerformEventStarted(event, emit),
      _CallPerformEventAnswered() => __onCallPerformEventAnswered(event, emit),
      _CallPerformEventEnded() => __onCallPerformEventEnded(event, emit),
      _CallPerformEventSetHeld() => __onCallPerformEventSetHeld(event, emit),
      _CallPerformEventSetMuted() => __onCallPerformEventSetMuted(event, emit),
      _CallPerformEventSentDTMF() => __onCallPerformEventSentDTMF(event, emit),
      _CallPerformEventAudioDeviceSet() => __onCallPerformEventAudioDeviceSet(event, emit),
      _CallPerformEventAudioDevicesUpdate() => __onCallPerformEventAudioDevicesUpdate(event, emit),
    };
  }

  Future<void> __onCallPerformEventStarted(_CallPerformEventStarted event, Emitter<CallState> emit) async {
    // _kUndefinedLine is not an instant fail here: it means the call was
    // started before the signaling handshake arrived (cold start) and the
    // main line will be allocated below, after the wait. WT-1554.

    final restoredCall = state.retrieveActiveCall(event.callId);
    final canPerformStart = switch (restoredCall?.processingStatus) {
      CallProcessingStatus.outgoingCreated => true,
      CallProcessingStatus.outgoingCreatedFromRefer => true,
      CallProcessingStatus.outgoingConnectingToSignaling => true,
      _ => false,
    };
    if (!canPerformStart) {
      _logger.info('__onCallPerformEventStarted: skipping due to stale status: ${restoredCall?.processingStatus}');
      await callkeep.reportConnectedOutgoingCall(event.callId);
      event.fulfill();
      return;
    } else {
      _logger.info('__onCallPerformEventStarted: proceeding with status: ${restoredCall?.processingStatus}');
    }

    ///
    /// Ensuring that the signaling client is connected before attempting to make an outgoing call
    ///

    var currentState = state;

    // Attempt to wait for signaling+handshake+registration+lines readiness
    // within kOutgoingCallSignalingWaitTimeout. Also covers the cold-start
    // case: if the call was parked with [_kUndefinedLine], wait until
    // linesCount > 0 so a real main line can be allocated below.
    final activeCallNow = currentState.retrieveActiveCall(event.callId);
    final hasUndefinedLine = activeCallNow?.line == _kUndefinedLine;
    // A registration the server already reported as failed, over a live socket, is
    // the answer the wait below would wait for: the wait watches the states that
    // come next, and while the server keeps the account unregistered no next state
    // comes, so the user would watch the call screen for the whole timeout before
    // being told the call cannot be placed.
    final registrationAlreadyFailed =
        currentState.isSignalingEstablished &&
        currentState.callServiceState.registrationIsCurrent &&
        currentState.callServiceState.registration?.status.isFailed == true;
    final needsWait = !registrationAlreadyFailed && (!currentState.isReadyForOutgoingCall || hasUndefinedLine);

    if (needsWait) {
      // Force-reconnect ONLY when the wait is caused by an actual signaling
      // gap (no handshake or no socket). Other wait reasons - registration
      // in flight, line config still pending, line parked - run over a
      // healthy socket and tearing it down would do harm.
      if (!currentState.isHandshakeEstablished || !currentState.isSignalingEstablished) {
        _reconnectController.notifyForceReconnect();
      }

      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          return activeCall.copyWith(processingStatus: CallProcessingStatus.outgoingConnectingToSignaling);
        }),
      );

      currentState = await stream
          .firstWhere((next) => _shouldExitOutgoingSignalingWait(next, event.callId), orElse: () => state)
          .timeout(kOutgoingCallSignalingWaitTimeout, onTimeout: () => state);
      if (isClosed) return;
    }

    // If the signaling client is not connected, decide how to clean up.
    if (!currentState.isSignalingEstablished) {
      event.fail();

      // If the call is no longer in outgoingConnectingToSignaling the hangup flow
      // has already taken over — avoid double-ending or showing a wrong notification.
      final waitingCall = state.retrieveActiveCall(event.callId);
      if (waitingCall?.processingStatus != CallProcessingStatus.outgoingConnectingToSignaling) {
        return;
      }

      // Notice that the tube was already hung up to avoid sending an extra event to the server
      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          return activeCall.copyWith(hungUpTime: clock.now());
        }),
      );

      // Remove local connection
      callkeep.endCall(event.callId);
      submitNotification(const CallWhileOfflineNotification());
      return;
    }

    if (currentState.callServiceState.registration?.status.isRegistered != true) {
      _logger.info('__onCallPerformEventStarted account is not registered');
      // When the refusal says the service itself cannot serve the account, asking the
      // user to check their account status would send them looking for a fault that
      // is not theirs.
      final serviceDown =
          currentState.callServiceState.registrationRejection == RegistrationRejection.platformUnavailable;
      submitNotification(serviceDown ? CallServiceUnavailableNotification() : CallWhileUnregisteredNotification());
      event.fail();
      // Failing the start is not enough on its own when it comes this early: Telecom
      // accepts the connection right after, and keeps it dialing with the call screen
      // up until the user hangs up. End it the way the offline branch above does.
      final refusedCall = state.retrieveActiveCall(event.callId);
      if (refusedCall?.processingStatus == CallProcessingStatus.outgoingCreated ||
          refusedCall?.processingStatus == CallProcessingStatus.outgoingCreatedFromRefer ||
          refusedCall?.processingStatus == CallProcessingStatus.outgoingConnectingToSignaling) {
        // A call parked without a line (placed before the handshake) leaves the parking line
        // here: the end the platform reports back would otherwise queue a decline of it for
        // the next handshake, and the server would be sent a decline of a call it never saw.
        emit(
          state.copyWithMappedActiveCall(
            event.callId,
            (activeCall) => activeCall.copyWith(
              hungUpTime: clock.now(),
              line: activeCall.line == _kUndefinedLine ? null : activeCall.line,
            ),
          ),
        );
        callkeep.endCall(event.callId);
      }
      return;
    }

    // Resolve the main line that was parked at mutation time (cold start, WT-1554).
    if (currentState.retrieveActiveCall(event.callId)?.line == _kUndefinedLine) {
      final line = currentState.retrieveIdleLine();
      if (line == null) {
        _logger.info('no idle main line after outgoing signaling wait (callId=${event.callId})');
        event.fail();
        _removeActiveCall(event.callId, emit);
        submitNotification(const GeneralUnableToCallNotification());
        return;
      }
      emit(state.copyWithMappedActiveCall(event.callId, (c) => c.copyWith(line: line)));
    }

    event.fulfill();
    add(_CallMutationEvent.performStart(event.callId, video: event.video));
  }

  Future<void> __onCallPerformEventAnswered(_CallPerformEventAnswered event, Emitter<CallState> emit) async {
    event.fulfill();

    final call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    // Prevent performing double answer and race conditions
    //
    // Main case happens when the call is answered from background(ios) or from the lock screen using navite controls
    // In such case performAnswered called emidiately and after signaling initialized via
    // [IncomingEvent] + (callAlreadyAnswered == true) > [callControlAnswered] > [performAnswered] called again
    //
    final canPerformAnswer = switch (call.processingStatus) {
      CallProcessingStatus.incomingFromPush => true,
      CallProcessingStatus.incomingFromOffer => true,
      CallProcessingStatus.incomingSubmittedAnswer => true,
      _ => false,
    };

    _logger.info(
      '__onCallPerformEventAnswered: callId=${event.callId} status=${call.processingStatus} '
      'hasOffer=${call.incomingOffer != null} signalingConnected=${_callSignaling.isConnected} '
      'appLifecycle=${state.currentAppLifecycleState}',
    );

    if (!canPerformAnswer) {
      _logger.info('__onCallPerformEventAnswered: skipping due to stale status: ${call.processingStatus}');
      return;
    }

    emit(
      state.copyWithMappedActiveCall(event.callId, (call) {
        return call.copyWith(processingStatus: CallProcessingStatus.incomingPerformingStarted);
      }),
    );

    add(_CallMutationEvent.performAnswer(event.callId));
  }

  Future<void> __onCallPerformEventEnded(_CallPerformEventEnded event, Emitter<CallState> emit) async {
    // Condition occur when the user interacts with a push notification before signaling is properly initialized.
    // In this case, the CallKeep method "reportNewIncomingCall" may return callIdAlreadyTerminated.
    if (state.retrieveActiveCall(event.callId)?.line == _kUndefinedLine) {
      // The call has no line yet, so the decline cannot be sent from here; it
      // is recorded for the next handshake, which knows the line and sends it
      // (the server's hangup, when it comes first, clears it). Until then the
      // record keeps a handshake plan from presenting the call again.
      _putTerminationRequest(
        QueuedTerminationRequest(
          type: QueuedTerminationRequestType.decline,
          callId: event.callId,
          line: null,
          declinedByUser: event.endedBy == CallkeepEndedBy.user,
        ),
      );
      add(_ResetStateEvent.completeCall(event.callId));
      return;
    }

    if (state.retrieveActiveCall(event.callId)?.wasHungUp == true) {
      // TODO: There's an issue where the user might have already ended the call, but the active call screen remains visible.
      if (state.isActive) _removeActiveCall(event.callId, emit);
      event.fail();
      return;
    }

    event.fulfill();
    _renegotiationCoordinator.callEnding(event.callId);
    add(_CallMutationEvent.performEnd(event.callId, event.endedBy));
  }

  Future<void> __onCallPerformEventSetHeld(_CallPerformEventSetHeld event, Emitter<CallState> emit) async {
    if (event.onHold) _renegotiationCoordinator.cancelPullResume(event.callId);
    event.fulfill();
    add(_CallMutationEvent.performSetHeld(event.callId, event.onHold));
  }

  Future<void> __onCallPerformEventSetMuted(_CallPerformEventSetMuted event, Emitter<CallState> emit) async {
    event.fulfill();
    add(_CallMutationEvent.performSetMuted(event.callId, event.muted));
  }

  Future<void> __onCallPerformEventSentDTMF(_CallPerformEventSentDTMF event, Emitter<CallState> emit) async {
    event.fulfill();
    add(_CallMutationEvent.performSendDTMF(event.callId, event.key));
  }

  Future<void> __onCallPerformEventAudioDeviceSet(
    _CallPerformEventAudioDeviceSet event,
    Emitter<CallState> emit,
  ) async {
    _logger.info('CallPerformEventAudioDeviceSet: ${event.device}');
    event.fulfill();
    add(_CallMutationEvent.performSetAudioDevice(event.callId, event.device));
  }

  Future<void> __onCallPerformEventAudioDevicesUpdate(
    _CallPerformEventAudioDevicesUpdate event,
    Emitter<CallState> emit,
  ) async {
    _logger.info('CallPerformEventAudioDevicesUpdate: ${event.devices}');
    event.fulfill();
    emit(state.copyWith(availableAudioDevices: event.devices));
  }

  // ─── Mutation event dispatcher ────────────────────────────────────────────

  Future<void> _onCallMutationEvent(_CallMutationEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _CallMutationEventPerformStart() => __onMutationPerformStart(event, emit),
      _CallMutationEventPerformAnswer() => __onMutationPerformAnswer(event, emit),
      _CallMutationEventPerformEnd() => __onMutationPerformEnd(event, emit),
      _CallMutationEventPerformSetHeld() => __onMutationPerformSetHeld(event, emit),
      _CallMutationEventPerformSetMuted() => __onMutationPerformSetMuted(event, emit),
      _CallMutationEventPerformSendDTMF() => __onMutationPerformSendDTMF(event, emit),
      _CallMutationEventPerformSetAudioDevice() => __onMutationPerformSetAudioDevice(event, emit),
      _CallMutationEventControlStart() => __onMutationControlStart(event, emit),
      _CallMutationEventControlAnswer() => __onMutationControlAnswer(event, emit),
      _CallMutationEventControlEnd() => __onMutationControlEnd(event, emit),
      _CallMutationEventControlSetHeld() => __onMutationControlSetHeld(event, emit),
      _CallMutationEventControlSetMuted() => __onMutationControlSetMuted(event, emit),
      _CallMutationEventControlSendDTMF() => __onMutationControlSendDTMF(event, emit),
      _CallMutationEventControlSwitchCamera() => __onMutationControlSwitchCamera(event, emit),
      _CallMutationEventControlSetCameraEnabled() => __onMutationControlSetCameraEnabled(event, emit),
      _CallMutationEventScreenShareAttach() => __onMutationScreenShareAttach(event, emit),
      _CallMutationEventScreenShareStop() => __onMutationScreenShareStop(event, emit),
      _CallMutationEventScreenShareVerify() => __onMutationScreenShareVerify(event, emit),
      _CallMutationEventControlBlindTransfer() => __onMutationControlBlindTransfer(event, emit),
      _CallMutationEventControlAttendedTransfer() => __onMutationControlAttendedTransfer(event, emit),
      _CallMutationEventControlAttendedApprove() => __onMutationControlAttendedApprove(event, emit),
      _CallMutationEventControlAttendedDecline() => __onMutationControlAttendedDecline(event, emit),
      _CallMutationEventSignalingIncoming() => __onMutationSignalingIncoming(event, emit),
      _CallMutationEventSignalingAccepted() => __onMutationSignalingAccepted(event, emit),
      _CallMutationEventSignalingDeclined() => __onMutationSignalingDeclined(event, emit),
      _CallMutationEventSignalingHangup() => __onMutationSignalingHangup(event, emit),
      _CallMutationEventSignalingCallUpdating() => __onMutationSignalingCallUpdating(event, emit),
      _CallMutationEventRenegotiate() => __onMutationRenegotiate(event, emit),
      _CallMutationEventResumeAfterPull() => __onMutationResumeAfterPull(event, emit),
      _CallMutationEventTrickleIce() => __onMutationTrickleIce(event, emit),
      _CallMutationEventIceGatheringComplete() => __onMutationIceGatheringComplete(event, emit),
      _CallMutationEventIceConnectionFailed() => __onMutationIceConnectionFailed(event, emit),
      _CallMutationEventRestartIce() => __onMutationRestartIce(event, emit),
      _CallMutationEventSlowlinkDetected() => __onMutationSlowlinkDetected(event, emit),
      _CallMutationEventSlowlinkCleared() => __onMutationSlowlinkCleared(event, emit),
      _CallMutationEventSlowlinkHidden() => __onMutationSlowlinkHidden(event, emit),
      _CallMutationEventRestoreCall() => __onMutationRestoreCall(event, emit),
      _ConferenceMutationEvent() => _onConferenceMutation(event, emit),
      _CallMutationEventControlLink() => __onMutationControlLink(event, emit),
      _CallMutationEventLinkedCallJoin() => __onMutationLinkedCallJoin(event, emit),
      _CallMutationEventLinkedCallFinish() => __onMutationLinkedCallFinish(event, emit),
      _CallMutationEventLinkedCallDetach() => __onMutationLinkedCallDetach(event, emit),
    };
  }

  /// Applies a change of the room. A merge or an add makes calls legs of the room, whose mixer
  /// carries their media: a screen share of such a call stops first, in this same mutation,
  /// before the room touches its connection - whoever asked for the merge, the person or the
  /// room retrying one.
  Future<void> _onConferenceMutation(_ConferenceMutationEvent event, Emitter<CallState> emit) async {
    final joining = switch (event) {
      _CallMutationEventControlMerge(:final callIds) => callIds,
      _CallMutationEventControlConferenceAdd(:final callId) => [callId],
      _ => const <String>[],
    };
    if (joining.any(_screenShare.holdsCallSender)) {
      await _stopScreenShare(ScreenShareStopReason.callChanged, emit);
    }
    await event.applyTo(_room, _conferenceWrite(emit));
  }

  /// Restricts [description] to the conference codecs for a call in or on
  /// its way into the room.
  ///
  /// The person's order goes only on this side's own offers. The far end's
  /// offer ([remote]) and every answer keep their order: this side sends the
  /// first codec of the far end's offer and the far end the first codec of
  /// this side's answer, so a reordered answer would split the two directions.
  void _keepConferenceCodecs(String callId, RTCSessionDescription description, {bool remote = false}) {
    final linked = state.linkedCall;
    final joining = linked?.callId == callId && linked?.purpose == LinkedCallPurpose.join;
    _room.restrictToConferenceCodecs(
      callId,
      description,
      joining: joining,
      reorder: !remote && description.type == 'offer',
    );
  }

  /// Whether [description], the far end's offer, is for a call in or on its
  /// way into the room and names a codec of the room.
  bool _takesConferenceCodecs(String callId, RTCSessionDescription description) {
    final linked = state.linkedCall;
    final joining = linked?.callId == callId && linked?.purpose == LinkedCallPurpose.join;
    return _room.takesConferenceCodecs(callId, description, joining: joining);
  }

  /// The SIP status an incoming call is refused with when its offer has no
  /// voice codec the person enabled: 488 Not Acceptable Here.
  static const _noUsableCodec = 488;

  /// How long a refusal of an update waits for the media server's word
  /// after Core acknowledged it; no error by then is the refusal taken.
  final Duration declineUpdateReplyWait;

  /// Applies one change the room asks for as one change of the state.
  ConferenceWrite _conferenceWrite(Emitter<CallState> emit) =>
      (update) => emit(_withConferenceUpdate(update));

  /// The state with [update] applied: the calls first, then the room, then
  /// the focus of a placed call.
  CallState _withConferenceUpdate(ConferenceUpdate update) {
    var next = state;
    if (update.unheld.isNotEmpty || update.transitions.isNotEmpty || update.frontCamera.isNotEmpty) {
      next = next.copyWithMappedActiveCalls((call) => _withConferenceUpdateOfCall(call, update));
    }
    if (update.conference case final conference?) next = next.copyWith(conference: conference);
    if (update.invitedVideo case (:final value)) next = next.copyWith(invitedVideo: value);
    if (update.settleFocus) next = next.copyWithPlacedCallFocusSettled();
    return next;
  }

  /// Words what the room has to tell the user.
  void _onConferenceNotice(ConferenceNotice notice) {
    // Not after close(): the call screen is gone, and the app's notifications
    // outlive it.
    if (isClosed) return;
    if (switch (notice) {
          RoomRefusedNotice(:final reason) => ConferenceRefusedNotification(reason),
          RoomFailedNotice(:final reason) => ConferenceFailedNotification(reason: reason),
          RoomEndedNotice() => const ConferenceEndedNotification(),
          CameraUnavailableNotice() => const CallUserMediaErrorNotification(),
          RoomFullNotice(:final limit) => ConferenceRoomFullNotification(limit: limit),
          // Said by the stop, which this asks for.
          ScreenShareLostNotice() => null,
        }
        case final notification?) {
      submitNotification(notification);
    }
    if (notice is ScreenShareLostNotice) {
      if (_screenShare.inRoom) _askScreenShareStop(ScreenShareStopReason.roomLost);
    }
  }

  /// Gives a call its audio back once it is an ordinary call again, as
  /// [CallState.audioFor] says one carries it. Returns whether there was a
  /// call to restore - nothing is done for one that is gone or going, nor
  /// for one the room released and nobody has resumed.
  Future<bool> _restoreCallAudio(String callId) async {
    if (state.retrieveActiveCall(callId)?.transition == CallTransition.releasedFromRoom) return false;
    return _applyCallAudio(callId, state.audioFor(callId));
  }

  /// [call] as [update] leaves it.
  static ActiveCall _withConferenceUpdateOfCall(ActiveCall call, ConferenceUpdate update) {
    var next = call;
    if (update.unheld.contains(call.callId)) next = next.copyWith(held: false);
    if (update.transitions.containsKey(call.callId)) next = next.copyWith(transition: update.transitions[call.callId]);
    if (update.frontCamera[call.callId] case final frontCamera?) next = next.copyWith(frontCamera: frontCamera);
    return next;
  }

  /// Carries out what the room asks of a call.
  void _onConferenceCommand(ConferenceCommand command) {
    if (isClosed) return;
    switch (command) {
      case RenegotiateLegCommand(:final callId):
        add(_CallMutationEvent.renegotiate(callId, state.retrieveActiveCall(callId)?.line));
      case RestoreLegHoldCommand(:final callId):
        add(_CallMutationEvent.performSetHeld(callId, true));
      case SetLegHeldCommand(:final callId, :final held):
        add(CallControlEvent.setHeld(callId, held));
      case EndLegCommand(:final callId, :final endedBy):
        add(CallControlEvent.ended(callId, endedBy: endedBy));
      case RetryMergeCommand(:final callIds):
        add(_CallMutationEvent.controlMerge(callIds));
      case RetryAddCommand(:final callId):
        add(_CallMutationEvent.controlConferenceAdd(callId));
      case SetLegCameraCommand(:final callId, :final enabled):
        add(_CallMutationEvent.controlSetCameraEnabled(callId, enabled));
    }
  }

  /// Gives a continuation of the room its turn in the queue. The room's
  /// connection outlives close(): it is torn down after the bloc has stopped
  /// taking events, and a step raised in between has nowhere to go.
  void _onConferenceStep(ConferenceStep step) {
    if (isClosed) return;
    add(_CallMutationEvent.conferenceStep(step));
  }

  /// The voice codec [callId] settled on, from the answer of its last
  /// offer/answer round; null when that cannot be read.
  Future<String?> _audioCodecInUse(String callId) async {
    final pc = await _callPeerConnectionManager.retrieve(callId, allowWaiting: false);
    if (pc == null) return null;
    final local = await pc.getLocalDescription();
    final answer = local?.type == 'answer' ? local : await pc.getRemoteDescription();
    final sdp = answer?.type == 'answer' ? answer?.sdp : null;
    return sdp == null ? null : RoomCodecs.codecOf(sdp);
  }

  // Stub handlers — replaced in Tasks 3-6
  Future<void> __onMutationPerformStart(_CallMutationEventPerformStart event, Emitter<CallState> emit) async {
    ///
    /// Initializing media streams
    ///
    ///
    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(processingStatus: CallProcessingStatus.outgoingInitializingMedia);
      }),
    );

    late final MediaStream localStream;
    try {
      localStream = await userMediaBuilder.build(
        video: event.video,
        frontCamera: state.retrieveActiveCall(event.callId)?.frontCamera,
      );
      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          return activeCall.copyWith(localStream: localStream);
        }),
      );
      await _onVideoStreamReady(event.callId);
    } catch (e, stackTrace) {
      _logger.warning('__onMutationPerformStart _getUserMedia', e, stackTrace);
      _callPeerConnectionManager.completeError(event.callId, e, stackTrace);
      add(_ResetStateEvent.completeCall(event.callId, endReason: CallkeepEndCallReason.failed));
      if (e is UserMediaTrackSetupError) {
        submitNotification(const CallMediaTrackSetupErrorNotification());
      } else {
        submitNotification(const CallUserMediaErrorNotification());
      }
      return;
    }

    ///
    /// Initializing peer connection and sending outgoing offer
    ///
    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(processingStatus: CallProcessingStatus.outgoingOfferPreparing);
      }),
    );

    try {
      final activeCall = state.retrieveActiveCall(event.callId);
      if (activeCall == null) return;

      final peerConnection = await _createPeerConnection(event.callId, activeCall.line);
      await Future.wait(localStream.getTracks().map((track) => peerConnection.addTrack(track, localStream)));

      // A pull (Replaces) takes over an existing call whose remote answer keeps its
      // original video m-line. Under the soft-mute strategy, add a recvonly video
      // m-line to the pull offer so the offer/answer media layouts match (otherwise
      // setRemoteDescription rejects the answer "order of m-lines ..."). recvonly
      // adds the m-line WITHOUT opening the camera, so an audio pull on a camera-
      // denied / camera-less device is unaffected. Under the hide-video strategy
      // video calls are not pullable at all; under the mirror strategy a video pull
      // already carries a real (camera-backed) video track from the started event's
      // video flag - so in both cases the recvonly m-line is not needed here.
      if (activeCall.fromReplaces != null && capabilities.callPullVideoStrategy == CallPullVideoStrategy.softMute) {
        await peerConnectionPolicyApplier?.apply(
          peerConnection,
          hasRemoteVideo: true,
          strategy: VideoOfferStrategy.recvonly,
        );
      }

      final localDescription = await peerConnection.createOffer({});
      sdpMunger?.apply(localDescription);
      _keepConferenceCodecs(event.callId, localDescription);
      _logger.infoPretty(localDescription.sdp, tag: '__onMutationPerformStart');

      // Need to initiate outgoing call before set localDescription to avoid races
      // between [OutgoingCallRequest] and [IceTrickleRequest]s.
      await _callSignaling.execute(
        OutgoingCallRequest(
          transaction: WebtritSignalingClient.generateTransactionId(),
          line: activeCall.line,
          from: activeCall.fromNumber,
          callId: activeCall.callId,
          number: activeCall.handle.normalizedValue(),
          jsep: localDescription.toMap(),
          referId: activeCall.fromReferId,
          replaces: activeCall.fromReplaces,
        ),
      );

      // In other cases setLocalDescription is called first; here it's delayed to avoid ICE race
      await peerConnection.setLocalDescription(localDescription);
      _callPeerConnectionManager.complete(event.callId, peerConnection);
      await callkeep.reportConnectingOutgoingCall(event.callId);

      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          return activeCall.copyWith(processingStatus: CallProcessingStatus.outgoingOfferSent);
        }),
      );
    } catch (e, stackTrace) {
      // Handles exceptions during the outgoing call perform event, sends a notification, stops the ringtone, and completes the peer connection with an error.
      // The specific error "Error setting ICE locally" indicates an issue with ICE (Interactive Connectivity Establishment) negotiation in the WebRTC signaling process.
      callErrorReporter.handle(e, stackTrace, '__onMutationPerformStart error:');
      await _ringback.stop(event.callId);
      _callPeerConnectionManager.completeError(event.callId, e, stackTrace);
      add(_ResetStateEvent.completeCall(event.callId));
    }
  }

  Future<void> __onMutationPerformAnswer(_CallMutationEventPerformAnswer event, Emitter<CallState> emit) async {
    ActiveCall? call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    try {
      /// Prevent performing answer without offer
      ///
      /// Main case happens when the call is answered from push event while signaling is disconnected
      /// and main [IncomingEvent] with offer wasnt received yet
      ///
      if (call.incomingOffer == null) {
        _logger.info(
          '__onMutationPerformAnswer: wait for offer '
          'signalingConnected=${_callSignaling.isConnected}',
        );

        // Signaling may still be disconnected when answering from push while the app was in background.
        // Trigger reconnect immediately so the offer can arrive — don't wait for AppLifecycleState.resumed.
        if (!_callSignaling.isConnected) {
          _logger.info('__onMutationPerformAnswer: signaling not connected, forcing reconnect');
          _reconnectController.notifyForceReconnect();
        }

        final offerWaitStart = DateTime.now();
        await stream
            .firstWhere((s) {
              final activeCall = s.retrieveActiveCall(event.callId);
              if (activeCall?.incomingOffer == null) {
                _logger.fine(
                  '__onMutationPerformAnswer: offer still pending '
                  'status=${activeCall?.processingStatus} '
                  'signalingConnected=${_callSignaling.isConnected} '
                  'elapsed=${DateTime.now().difference(offerWaitStart).inMilliseconds}ms',
                );
              }
              // A call that left the state meanwhile - refused for its offer,
              // or hung up by the far end - has no offer to wait for.
              return activeCall == null || activeCall.incomingOffer != null;
            })
            .timeout(
              const Duration(seconds: 10),
              onTimeout: () {
                _logger.warning(
                  '__onMutationPerformAnswer: offer wait timed out — '
                  'signalingConnected=${_callSignaling.isConnected} '
                  'elapsed=${DateTime.now().difference(offerWaitStart).inMilliseconds}ms',
                );
                throw TimeoutException('Timed out waiting for offer');
              },
            );

        final offerWaitMs = DateTime.now().difference(offerWaitStart).inMilliseconds;
        _logger.info('__onMutationPerformAnswer: offer received after ${offerWaitMs}ms');

        final offered = state.retrieveActiveCall(event.callId);
        if (offered == null) {
          _logger.info('__onMutationPerformAnswer: the call ended while its offer was awaited');
          return;
        }
        call = offered;
      }
      final offer = call.incomingOffer!;

      _logger.info('__onMutationPerformAnswer: processing offer, hasVideo=${offer.hasVideo}, callVideo=${call.video}');

      emit(
        state.copyWithMappedActiveCall(event.callId, (call) {
          return call.copyWith(processingStatus: CallProcessingStatus.incomingInitializingMedia);
        }),
      );

      // The camera follows the state the call PRESENTS, not the raw offer:
      // after a soft-mute downgrade the offer still advertises m=video, and
      // answering with the camera on would silently put the user on air in a
      // call their UI shows as audio. `call.video` carries the offer value
      // updated by media_state; the explicit remoteCameraEnabled check also
      // survives incoming-event replays that reset `video` from the jsep.
      final answerWithVideo = call.video && call.remoteCameraEnabled != false;
      final localStream = await userMediaBuilder
          .build(video: answerWithVideo, frontCamera: call.frontCamera, allowAudioFallback: true)
          .timeout(_getUserMediaPushKitTimeout, onTimeout: _onGetUserMediaPushKitTimeout);
      final peerConnection = await _createPeerConnection(event.callId, call.line);
      await Future.forEach(localStream.getTracks(), (t) => peerConnection.addTrack(t, localStream));

      final hasVideo = localStream.getVideoTracks().isNotEmpty;
      // The offer requested video but the stream came back audio-only: the
      // camera was downgraded. Confirm it is a permission denial (not a
      // hardware failure) before hinting the user toward app settings.
      final videoDowngraded = offer.hasVideo && !hasVideo;
      final videoPermissionDenied = videoDowngraded && !(await _isCameraPermissionGranted());
      emit(
        state.copyWithMappedActiveCall(event.callId, (call) {
          return call.copyWith(
            video: hasVideo,
            videoPermissionDenied: videoPermissionDenied,
            localStream: localStream,
            processingStatus: CallProcessingStatus.incomingAnswering,
          );
        }),
      );
      if (videoPermissionDenied) {
        submitNotification(const CallVideoDowngradedNotification());
      }
      await _onVideoStreamReady(event.callId);

      final remoteDescription = offer.toDescription();
      sdpSanitizer?.apply(remoteDescription);
      _logger.infoPretty(remoteDescription.sdp, tag: '__onMutationPerformAnswer remoteDescription');
      await peerConnection.setRemoteDescription(remoteDescription);
      _logger.info('__onMutationPerformAnswer: remoteDescription set');

      final localDescription = await peerConnection.createAnswer({});
      sdpMunger?.apply(localDescription);
      _logger.infoPretty(localDescription.sdp, tag: '__onMutationPerformAnswer localDescription');

      // According to RFC 8829 5.6 (https://datatracker.ietf.org/doc/html/rfc8829#section-5.6),
      // localDescription should be set before sending the answer to transition into stable state.
      await peerConnection.setLocalDescription(localDescription).catchError((e) => throw SDPConfigurationError(e));
      _logger.info('__onMutationPerformAnswer: localDescription set, sending AcceptRequest');

      // Re-check that the call still exists before sending AcceptRequest.
      // __onCallSignalingEventHangup may have run concurrently (e.g. 487 "Request Terminated"
      // from the server while SDP was being prepared), removing the call from state.
      // Sending accept on an already-terminated line results in a 4610 disconnect.
      if (state.retrieveActiveCall(event.callId) == null) {
        _logger.info('__onMutationPerformAnswer: call terminated during SDP setup, skipping AcceptRequest');
        _callPeerConnectionManager.completeError(
          event.callId,
          Exception('call terminated during SDP setup'),
          StackTrace.current,
        );
        // __onCallSignalingEventHangup emits copyWithPopActiveCall before awaiting
        // callkeep.reportEndCall, so the native side may not have been notified yet.
        // Call it explicitly here to avoid leaving the Telecom connection in ACTIVE state.
        // Callkeep handles double calls gracefully (already-disconnected is a no-op).
        await callkeep.reportEndCall(
          event.callId,
          call.displayName ?? call.handle.value,
          CallkeepEndCallReason.unanswered,
        );
        return;
      }

      _logger.info(
        '__onMutationPerformAnswer: AcceptRequest callId=${call.callId} line=${call.line} eventCallId=${event.callId}',
      );
      await _callSignaling.execute(
        AcceptRequest(
          transaction: WebtritSignalingClient.generateTransactionId(),
          line: call.line,
          callId: call.callId,
          jsep: localDescription.toMap(),
        ),
      );

      _logger.info('__onMutationPerformAnswer: AcceptRequest sent, completing peer connection');
      _callPeerConnectionManager.complete(event.callId, peerConnection);
    } catch (e, stackTrace) {
      _logger.warning(
        '__onMutationPerformAnswer: failed callId=${event.callId} error=$e code:${e is SignalingErrorException ? e.code : 'N/A'}, reason=${e is SignalingErrorException ? e.reason : 'N/A'}',
        stackTrace,
      );

      // If call gone right before answer, consider it as normal flow and avoid showing error notification
      // TODO: implement signaling request response mechanism and handle request specific result instead of catching global errors
      if (e is SignalingErrorException && e.code == _callGoneErrorCode) {
        _callPeerConnectionManager.completeError(event.callId, e, stackTrace);
        add(_ResetStateEvent.completeCall(event.callId));
        _addToRecents(call!);
        return;
      }

      // If the server closed the connection because the line no longer exists (4610 "call request on wrong line"),
      // the call is already gone on the server side — clean up locally without sending a decline request.
      // Sending decline here would cause a reconnect loop: each reconnect attempt would send decline again,
      // receive 4610 again, disconnect again, and reconnect indefinitely.
      if (e is SignalingTransactionTerminateByDisconnectException &&
          e.closeCode == SignalingDisconnectCode.requestCallIdError.code) {
        _callPeerConnectionManager.completeError(event.callId, e, stackTrace);
        _addToRecents(call!);
        add(_ResetStateEvent.completeCall(event.callId, endReason: CallkeepEndCallReason.unanswered));
        return;
      }

      _callPeerConnectionManager.completeError(event.callId, e, stackTrace);
      _addToRecents(call!);
      add(_ResetStateEvent.completeCall(event.callId, endReason: CallkeepEndCallReason.unanswered));

      // If the WS was already closed when the answer flow failed, the server-side
      // call session is gone — sending DeclineRequest on the reconnected WS would
      // target a stale call and trigger another 4610 close.
      if (e is SignalingTransactionTerminateByDisconnectException) {
        callErrorReporter.handle(e, stackTrace, '__onMutationPerformAnswer error:');
        return;
      }

      // If the call was already removed from state (e.g. __onCallSignalingEventHangup
      // ran concurrently while we were building media or preparing SDP), the server
      // already terminated the call — no need to decline.
      if (state.retrieveActiveCall(event.callId) == null) {
        callErrorReporter.handle(e, stackTrace, '__onMutationPerformAnswer error:');
        return;
      }

      // A microphone or camera the system refused is the user's to fix: tell them, as an
      // outgoing call does, or the answered call just disappears.
      if (e is UserMediaError) callErrorReporter.handle(e, stackTrace, '__onMutationPerformAnswer error:');

      // For non-disconnect errors (e.g. UserMediaError, SDP errors) the server line
      // may still be alive. Send DeclineRequest to clean it up, and handle 4610 in
      // the inner catch — that means the caller already hung up server-side.

      _dispatchTerminationRequest(
        request: QueuedTerminationRequest(
          type: QueuedTerminationRequestType.decline,
          line: call.line,
          callId: call.callId,
        ),
        source: '__onMutationPerformAnswer',
      );
    }
  }

  Future<void> __onMutationPerformEnd(_CallMutationEventPerformEnd event, Emitter<CallState> emit) async {
    try {
      await _ringback.stop(event.callId);

      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          final activeCallUpdated = activeCall.copyWith(hungUpTime: clock.now());
          _addToRecents(activeCallUpdated);
          return activeCallUpdated;
        }),
      );

      await state.performOnActiveCall(event.callId, (activeCall) async {
        if (activeCall.isIncoming && !activeCall.wasAccepted) {
          await _dispatchTerminationRequest(
            request: QueuedTerminationRequest(
              type: QueuedTerminationRequestType.decline,
              line: activeCall.line,
              callId: activeCall.callId,
              // The platform says who ended the call: a decline is the user's only when a person
              // ended it on this device, not when the ring timed out or the app ended it itself.
              declinedByUser: event.endedBy == CallkeepEndedBy.user,
            ),
            source: '__onMutationPerformEnd',
          ).timeout(Duration(seconds: 1), onTimeout: () {});
        } else {
          // Skip hangup when a blind transfer is in Transfering state (server started to process it).
          // In this state the SIP dialog may already be closed server-side via REFER; sending hangup
          // results in a 4610 "call request on wrong line" rejection and an unexpected WebSocket disconnect.
          final isBlindTransferInTransferingState = switch (activeCall.transfer) {
            Transfering(:final fromBlindTransfer) => fromBlindTransfer,
            _ => false,
          };

          if (!isBlindTransferInTransferingState) {
            await _dispatchTerminationRequest(
              request: QueuedTerminationRequest(
                type: QueuedTerminationRequestType.hangup,
                line: activeCall.line,
                callId: activeCall.callId,
              ),
              source: '__onMutationPerformEnd',
            ).timeout(Duration(seconds: 1), onTimeout: () {});
          }
        }

        // Need to close peer connection after the signaling request (decline/hangup) has been sent,
        // or after skipping it for blind transfer, to prevent "Simulate a 'hangup' coming from the
        // application" triggered by "No WebRTC media anymore".
        // Release the local stream before closing the peer connection: on Android stopping a track
        // only disables it, and WebRTC stops the microphone only while the track is still on a
        // sender. A call that never started sending (cancelled while ringing) whose connection is
        // closed first keeps the microphone recording until the next call ends. A failed release
        // must not keep the connection open.
        await _releaseLocalStream(activeCall.localStream).catchError((e) {
          _logger.warning('__onMutationPerformEnd: _releaseLocalStream error $e');
        });
        await _callPeerConnectionManager.disposePeerConnection(activeCall.callId);
      });

      _removeActiveCall(event.callId, emit);
    } finally {
      // Release the post-cancel enqueue guard so the entry does not accumulate
      // for the lifetime of the signaling module.
      _callSignaling.clearTerminatingMark(event.callId);
    }
  }

  Future<void> __onMutationPerformSetHeld(_CallMutationEventPerformSetHeld event, Emitter<CallState> emit) async {
    if (state.isConferenced(event.callId)) {
      // A leg of the room is not held or resumed on its own: the plugin
      // already answers such a request with callIsGrouped, and the server
      // would refuse it as line_in_conference. Nothing changes here.
      _logger.info('__onMutationPerformSetHeld: ${event.callId} is a conference leg, ignoring onHold=${event.onHold}');
      return;
    }
    try {
      final activeCall = state.retrieveActiveCall(event.callId);
      if (activeCall == null) return;
      final peerConnection = await _callPeerConnectionManager.retrieve(event.callId, allowWaiting: false);
      final heldByOffer = await peerConnection?.heldByOffer() ?? false;
      switch (_offerHolds.onSetHeld(event.callId, onHold: event.onHold, heldByOffer: heldByOffer)) {
        case OfferHoldStep.resumeFirst:
          _logger.info('__onMutationPerformSetHeld: ${event.callId} resumes its offer first, the unhold once answered');
          await _resumeFromOfferHold(event.callId);
          return;
        case OfferHoldStep.nothing:
          _logger.info('__onMutationPerformSetHeld: ${event.callId} is held by its offer, nothing to send');
          emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(held: true)));
          return;
        case OfferHoldStep.send:
          break;
      }
      final transaction = WebtritSignalingClient.generateTransactionId();
      final request = event.onHold
          ? HoldRequest(
              transaction: transaction,
              line: activeCall.line,
              callId: activeCall.callId,
              direction: HoldDirection.inactive,
            )
          : UnholdRequest(transaction: transaction, line: activeCall.line, callId: activeCall.callId);
      final pending = _callSignaling.execute(request);
      // No future means nothing was sent, not an acknowledged transition.
      // In particular, it must not release a former leg's local isolation.
      if (pending == null) return;
      try {
        await pending;
      } catch (e) {
        if (!_renegotiationCoordinator.isTransientSignalingFailure(e)) rethrow;
        // Lost with the signaling, the hold is treated as one that did not
        // happen: the call stays and keeps its state. The request may still have
        // reached the server, so the two can differ until the next hold or
        // unhold, which the server answers either way - the same as a reply
        // that timed out always did.
        _logger.warning('__onMutationPerformSetHeld: ${e.runtimeType}, let call survive');
        return;
      }

      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          return activeCall.copyWith(held: event.onHold);
        }),
      );
      // The resume this call was held back for: the server took it, so the
      // leg is an ordinary call again and gets its audio with it.
      if (!event.onHold && state.retrieveActiveCall(event.callId)?.transition == CallTransition.releasedFromRoom) {
        emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(transition: null)));
        await _restoreCallAudio(event.callId);
      }
    } on SignalingErrorException catch (e, stackTrace) {
      // A hold the server declined is only a hold that did not happen: the call is
      // still up and still carrying audio, and the one thing lost is the state
      // change. Ending the call over it would turn a refused control into a
      // dropped call. Once a line can belong to a conference the server declines
      // to hold a single leg of one, so this is a routine answer, not a fault.
      if (e.code != _callGoneErrorCode) {
        _logger.warning('__onMutationPerformSetHeld: server declined (${e.code}), let call survive');
        return;
      }
      // Code 410 does not say the hold failed, it says there is no call to hold.
      // Keeping it alive locally would strand a call the server has already
      // forgotten.
      _endCallAfterFailedHold(event.callId, e, stackTrace);
    } catch (e, stackTrace) {
      // A fault in this client, not a refused request.
      _endCallAfterFailedHold(event.callId, e, stackTrace);
    } finally {
      // However it went, the call is no longer between the room and being an
      // ordinary one: either the server took the hold, or it refused and the
      // call is live outside the room, which the room must stand aside for.
      if (state.retrieveActiveCall(event.callId)?.leavingRoom == true) {
        emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(transition: null)));
      }
      // A switch that reached the server has settled, refusal included, so the
      // next tap asking for the same conversation is a fresh request rather
      // than a repeat of one in flight.
      _conversationSwitchInFlight = null;
    }
  }

  /// A resume of a call held by its offer gives it the microphone back; a
  /// failure here leaves the call up, resumed on the server.
  Future<void> _resumeFromOfferHold(String callId) async {
    try {
      final peerConnection = await _callPeerConnectionManager.retrieve(callId, allowWaiting: false);
      if (await peerConnection?.resumeFromOfferHold() ?? false) _logger.info('_resumeFromOfferHold: $callId');
    } catch (e, stackTrace) {
      callErrorReporter.handle(e, stackTrace, '_resumeFromOfferHold error');
    }
  }

  void _endCallAfterFailedHold(String callId, Object error, StackTrace stackTrace) {
    callErrorReporter.handle(error, stackTrace, '__onMutationPerformSetHeld error');
    _callPeerConnectionManager.completeError(callId, error, stackTrace);
    add(_ResetStateEvent.completeCall(callId));
  }

  Future<void> __onMutationPerformSetMuted(_CallMutationEventPerformSetMuted event, Emitter<CallState> emit) async {
    if (state.isConferenced(event.callId)) {
      // The leg's own microphone left its connection when it joined the room,
      // so there is nothing there to silence: what the host speaks into is
      // the room. A mute for a leg is a mute of the room, and this is the
      // entrypoint the operating system's own call controls come through.
      //
      // Nothing in the notice says whether a person asked for it: the
      // platform reports a call's mute state for any reason at all, its own
      // republications and this client's own commands included, and a report
      // can be overtaken by a later intent while it is still on its way.
      // What tells them apart is what was asked for and in which order, so a
      // report that answers the oldest command still outstanding for that
      // call is that command coming home and nothing more.
      if (!_room.consumeMuteEcho(event.callId, event.muted) && event.muted != state.conference.selfMuted) {
        await _room.setSelfMuted(event.muted, _conferenceWrite(emit));
      }
    }

    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(muted: event.muted);
      }),
    );

    // The mute is recorded and the connection then brought into line with the
    // state, rather than commanded from here: what a call carries is one rule
    // ([CallState.audioFor]), and a leg the room released while the host is
    // still on a call outside it stays silent whatever its own mute says.
    if (!state.isConferenced(event.callId)) {
      await _applyCallAudio(event.callId, state.audioFor(event.callId));
    }
  }

  Future<void> __onMutationPerformSendDTMF(_CallMutationEventPerformSendDTMF event, Emitter<CallState> emit) async {
    await state.performOnActiveCall(event.callId, (activeCall) async {
      final peerConnection = await _callPeerConnectionManager.retrieve(event.callId);
      if (peerConnection == null) {
        _logger.warning('__onMutationPerformSendDTMF: peerConnection is null');
      } else {
        // A muted call keeps its audio sender but not the microphone on it,
        // and a key pressed then still has to reach the far end - an IVR
        // menu is often dialled muted. So the sender is found by its
        // transceiver, as mute finds it, not by the track it carries.
        final audioSender = await peerConnection.audioSender();
        if (audioSender == null) {
          _logger.warning('__onMutationPerformSendDTMF: can\'t send DTMF, no audio sender');
          return;
        }
        try {
          await audioSender.dtmfSender.insertDTMF(event.key);
        } on PlatformException catch (e) {
          _logger.warning('__onMutationPerformSendDTMF: can\'t send DTMF: ${e.message}');
        }
      }
    });
  }

  Future<void> __onMutationPerformSetAudioDevice(
    _CallMutationEventPerformSetAudioDevice event,
    Emitter<CallState> emit,
  ) async {
    emit(state.copyWith(audioDevice: event.device));
  }

  Future<void> __onMutationControlStart(_CallMutationEventControlStart e, Emitter<CallState> emit) async {
    await _startOutgoing(
      emit,
      handle: e.handle,
      video: e.video,
      displayName: e.displayName,
      fromNumber: e.fromNumber,
      fromReplaces: e.fromReplaces,
      source: '__onMutationControlStart',
    );
  }

  /// Places an outgoing call: picks its line, holds the calls it would
  /// otherwise end, and hands it to callkeep. [source] names whoever asked,
  /// in the log and in what is reported.
  ///
  /// [link] is set in the same state as the call itself, so nothing ever sees
  /// a linked call that is not yet known to be one.
  Future<void> _startOutgoing(
    Emitter<CallState> emit, {
    required CallkeepHandle handle,
    required bool video,
    required String? displayName,
    required String? fromNumber,
    required String? fromReplaces,
    required String source,
    LinkedCall Function(String callId)? link,
  }) async {
    // De-duplicate retry taps on the same destination while a previous attempt
    // has not yet sent its SIP INVITE. Covers every pre-offer-sent outgoing
    // status (created / created-from-refer / connecting-to-signaling /
    // initializing-media / offer-preparing) so the dedup catches both the
    // parked cold-start case and the short window before callkeep's perform
    // callback fires. Without this, each tap allocates the next idle line and
    // the user ends up with N parallel pending calls to the same number
    // instead of a single retry. WT-1554.
    final pendingToSameHandle = state.activeCalls.firstWhereOrNull(
      (c) =>
          c.direction == CallDirection.outgoing && c.processingStatus.isPreOfferSent && c.handle.value == handle.value,
    );
    if (pendingToSameHandle != null) {
      _logger.info('$source: ignoring duplicate tap, outgoing call to ${handle.value} already pending');
      // Bring the user back to the pending call screen so the tap feels
      // acknowledged, and on that call: the person is placing it again.
      emit(state.copyWithFocusOnPlacedCall(pendingToSameHandle.callId).copyWith(minimized: false));
      return;
    }

    int? line;
    if (fromNumber != null) {
      // Guest line is implied; signaling layer handles it without a line index.
      line = null;
    } else {
      line = state.pickOutgoingMainLine();
      if (line == null) {
        // Lines are known and all main lines are in use - fail fast.
        _logger.info('$source no idle line');
        submitNotification(const GeneralUnableToCallNotification());
        return;
      }
    }

    /// If there is an active call, the call should be put on hold before making a new call.
    /// Or it will be ended automatically by platform (via callkeep:performEndAction).
    /// The conference room's legs are not among them - see [CallState.callIdsToHoldBeforeOutgoing].
    await Future.forEach(state.callIdsToHoldBeforeOutgoing, (String callId) async {
      await callkeep.setHeld(callId, onHold: true);
    });

    final callId = WebtritSignalingClient.generateCallId();
    final contactName = (await contactResolver.resolve(handle.value))?.maybeName;
    final shownName = contactName ?? displayName;

    final newCall = ActiveCall(
      direction: CallDirection.outgoing,
      line: line,
      callId: callId,
      handle: handle,
      displayName: shownName,
      video: video,
      fromNumber: fromNumber,
      fromReplaces: fromReplaces,
      createdTime: clock.now(),
      processingStatus: CallProcessingStatus.outgoingCreated,
    );
    emit(
      state
          .copyWithPushActiveCall(newCall)
          .copyWithFocusOnPlacedCall(callId)
          .copyWith(minimized: false, linkedCall: link?.call(callId) ?? state.linkedCall),
    );

    final callkeepError = await callkeep.startCall(
      callId,
      handle,
      displayNameOrContactIdentifier: shownName,
      hasVideo: video,
      proximityEnabled: !video,
    );

    if (callkeepError != null) {
      if (callkeepError == CallkeepCallRequestError.selfManagedPhoneAccountNotRegistered) {
        CrashlyticsUtils.recordError(
          'CallBloc - $source selfManagedPhoneAccountNotRegistered',
          information: ['callId: $callId', 'handle: ${handle.value}'],
        );
      } else {
        _logger.warning('$source error: $callkeepError');
        onDiagnosticReportRequested(callId, callkeepError);
      }
      _removeActiveCall(callId, emit);
    }
  }

  Future<void> __onMutationControlAnswer(_CallMutationEventControlAnswer e, Emitter<CallState> emit) async {
    try {
      final error = await callkeep.answerCall(e.callId);
      if (error == null) return;
      _logger.warning('__onMutationControlAnswer error: $error');
    } catch (error, stackTrace) {
      _logger.warning('__onMutationControlAnswer failed', error, stackTrace);
    }
    // The request failed - the platform refused it, or the request itself threw - so no answer is
    // submitted any more: the call simply rings again. Left as submitted, every further press on
    // Accept would be dropped as a double tap and the call could not be answered from the app at
    // all. A call that has moved on meanwhile - the platform began the answer all the same, or the
    // call is being ended - is left as it is.
    emit(
      state.copyWithMappedActiveCall(e.callId, (call) {
        if (call.processingStatus != CallProcessingStatus.incomingSubmittedAnswer) return call;
        return call.copyWith(processingStatus: call.incomingRingingStatus);
      }),
    );
  }

  Future<void> __onMutationControlEnd(_CallMutationEventControlEnd e, Emitter<CallState> emit) async {
    // Cancel any queued signaling requests for this call immediately.
    // Handles the case where OutgoingCallRequest is still waiting in the queue
    // (no connection yet) — without this, it would be sent on reconnect,
    // causing the callee to see a phantom incoming call, and local cleanup
    // (ringback stop, PeerConnection disposal) would be delayed by the
    // 30-second queue timeout.
    _callSignaling.cancelRequestsByCallId(e.callId);

    final error = await callkeep.endCall(e.callId, endedBy: e.endedBy);
    // Handle the case where the local connection is no longer available,
    // sending the call completion event directly to the signaling. No platform
    // end follows, so the one asked for stands in for it, with the same initiator.
    if (error == CallkeepCallRequestError.unknownCallUuid) {
      add(_CallPerformEvent.ended(e.callId, e.endedBy));
    }
    if (error != null) _logger.warning('__onMutationControlEnd error: $error');
  }

  Future<void> __onMutationControlSetHeld(_CallMutationEventControlSetHeld e, Emitter<CallState> emit) async {
    final error = await callkeep.setHeld(e.callId, onHold: e.onHold);
    if (error == null) return;
    _logger.warning('__onMutationControlSetHeld error: $error');
    // No perform event will follow a request the platform refused, so nothing
    // else would clear a call the room released: left marked, it would keep the
    // room from ever standing aside for it.
    if (state.retrieveActiveCall(e.callId)?.leavingRoom == true) {
      emit(state.copyWithMappedActiveCall(e.callId, (call) => call.copyWith(transition: null)));
    }
  }

  Future<void> __onMutationControlSetMuted(_CallMutationEventControlSetMuted e, Emitter<CallState> emit) async {
    final error = await callkeep.setMuted(e.callId, muted: e.muted);
    if (error != null) _logger.warning('__onMutationControlSetMuted error: $error');
  }

  Future<void> __onMutationControlSendDTMF(_CallMutationEventControlSendDTMF e, Emitter<CallState> emit) async {
    final error = await callkeep.sendDTMF(e.callId, e.key);
    if (error != null) _logger.warning('__onMutationControlSendDTMF error: $error');
  }

  Future<void> __onMutationControlSwitchCamera(_CallMutationEventControlSwitchCamera e, Emitter<CallState> emit) async {
    final frontCamera = await state.performOnActiveCall(e.callId, (activeCall) {
      final videoTrack = activeCall.localStream?.getVideoTracks()[0];
      if (videoTrack != null) return Helper.switchCamera(videoTrack);
    });
    emit(
      state.copyWithMappedActiveCall(e.callId, (activeCall) {
        return activeCall.copyWith(frontCamera: frontCamera);
      }),
    );
  }

  /// Enables or disables the camera for the active call, using local track enable state.
  ///
  /// If its audiocall, try to upgrade to videocal using renegotiation
  /// by adding the tracks to the peer connection.
  /// after success [_createPeerConnection].onRenegotiationNeeded will fired accordingly to webrtc state
  /// then [__onCallSignalingEventAccepted] will be called as acknowledge of [UpdateRequest] with new remote jsep.
  ///
  /// **Mute Implementation Note:**
  /// Currently, this method implements a **"Soft Mute"** strategy by toggling
  /// [MediaStreamTrack.enabled] instead of a **"Hard Mute"** (changing
  /// [RTCRtpTransceiver] direction to [TransceiverDirection.RecvOnly]).
  ///
  /// **Reason:** It was observed that switching to `RecvOnly` causes the server
  /// to stop sending the *incoming* video stream to the client.
  /// This behavior suggests that the server infrastructure might interpret the cessation
  /// of outgoing RTP packets as a connection timeout or does not correctly handle
  /// the session modification in the current configuration. "Soft Mute" avoids this
  /// by keeping the channel active (sending black/empty frames).
  Future<void> __onMutationControlSetCameraEnabled(
    _CallMutationEventControlSetCameraEnabled e,
    Emitter<CallState> emit,
  ) async {
    final activeCall = state.retrieveActiveCall(e.callId);
    if (activeCall == null) return;
    final callId = e.callId;

    final localStream = activeCall.localStream;
    if (localStream == null) return;

    final currentVideoTrack = localStream.getVideoTracks().firstOrNull;
    if (currentVideoTrack != null) {
      currentVideoTrack.enabled = e.enabled;
      // A usable video track exists, so camera permission is granted: clear any
      // stale downgrade hint left from an earlier audio-only answer.
      emit(
        state.copyWithMappedActiveCall(callId, (call) => call.copyWith(video: e.enabled, videoPermissionDenied: false)),
      );
      // Soft mute changes no SDP, so the remote side cannot learn about the
      // camera state from the media plane - signal it explicitly (matters
      // most while the call is still ringing on the other end).
      _sendMediaState(activeCall, video: e.enabled);
      if (e.enabled) {
        await _mediaManager.onVideoEnabled(e.callId, speakerDevice: state.availableAudioDevices.getSpeaker);
      } else {
        final speakerActive = state.shownAudioDevice?.type == CallAudioDeviceType.speaker;
        await _mediaManager.onVideoDisabled(
          e.callId,
          speakerActive: speakerActive,
          earpieceDevice: state.availableAudioDevices.getEarpiece,
        );
        await callkeep.reportUpdateCall(e.callId, hasVideo: false);
      }
      return;
    }

    if (activeCall.held == true) return;

    final peerConnection = await _callPeerConnectionManager.retrieve(e.callId);
    if (peerConnection == null) return;

    // Randomize a little bit to avoid double upgrade collisions
    final preDelay = Random().nextInt(2000);
    await Future.delayed(Duration(milliseconds: preDelay));

    try {
      final newVideoTrack = await userMediaBuilder.ensureVideoTrack(localStream, frontCamera: activeCall.frontCamera);
      if (newVideoTrack == null) {
        submitNotification(const CallUserMediaErrorNotification());
        await _syncVideoPermissionDenied(callId, emit);
        return;
      }

      // Found by its transceiver too: a screen share that stopped on a call whose camera was off
      // left the sender empty, and a second video line must not be added beside it.
      final videoSender = await peerConnection.videoSender();

      if (videoSender != null) {
        await videoSender.replaceTrack(newVideoTrack);
      } else {
        final videoSenderResult = await peerConnection.safeAddTrack(newVideoTrack, localStream);
        _checkSenderResult(videoSenderResult, 'video');
      }

      emit(
        state.copyWithMappedActiveCall(e.callId, (call) => call.copyWith(video: true, videoPermissionDenied: false)),
      );
      // The added track reaches the remote side only after renegotiation
      // completes (post-answer for a ringing call) - signal the camera state
      // explicitly so the remote UI can reflect the upgrade right away.
      _sendMediaState(activeCall, video: true);
      await _mediaManager.onVideoEnabled(e.callId, speakerDevice: state.availableAudioDevices.getSpeaker);
      await callkeep.reportUpdateCall(e.callId, hasVideo: true);
    } on UserMediaError catch (e) {
      _logger.warning('__onMutationControlSetCameraEnabled cant enable: $e');
      submitNotification(const CallUserMediaErrorNotification());
      await _syncVideoPermissionDenied(callId, emit);
    }
  }

  // --- Screen share -----------------------------------------------------------------------------
  //
  // Where a share goes and whether it may start or go on is the coordinator's
  // (ScreenShareCoordinator): a call's own video sender, or the room's video for a leg of the room
  // and for a call an invitation to a room came through. This runs its steps - the consent, the
  // service and the capture outside the queues, the attach and the stop in the mutation queue -
  // tells the person what went wrong, and maps the share into the state (CallState.screenShare).

  /// Starts a screen share from the call. The consent, the service and the capture run outside the
  /// queues: the consent is a system dialog the person may keep open, and neither a hangup (a
  /// control event) nor anything in the mutation queue may wait for it. Only the step that hands
  /// the screen to its destination is queued.
  Future<void> _onCallControlEventScreenShareStarted(
    _CallControlEventScreenShareStarted event,
    Emitter<CallState> emit,
  ) async {
    final attempt = _screenShare.begin(state, event.callId);
    if (attempt == null) {
      _logger.info('screenShareStarted: no share can start from ${event.callId} now');
      return;
    }
    unawaited(_captureScreen(attempt));
  }

  Future<void> _captureScreen(Object attempt) async {
    final result = await _screenShare.capture(attempt);
    if (isClosed) return;
    switch (result) {
      case ScreenShareCaptureResult.captured:
        add(_CallMutationEvent.screenShareAttach(attempt));
      case ScreenShareCaptureResult.failed:
        submitNotification(const ScreenShareFailedNotification());
      case ScreenShareCaptureResult.refused || ScreenShareCaptureResult.cancelled:
        // A refused consent is the person's own answer; a cancelled attempt was stopped by them or
        // by the call. The capture left nothing behind either way.
        break;
    }
  }

  Future<void> _onCallControlEventScreenShareStopped(
    _CallControlEventScreenShareStopped event,
    Emitter<CallState> emit,
  ) async {
    _askScreenShareStop(ScreenShareStopReason.user);
  }

  /// Queues the stop of the share, once, whatever asks for it.
  void _askScreenShareStop(ScreenShareStopReason reason) {
    if (isClosed || !_screenShare.markStopping()) return;
    add(_CallMutationEvent.screenShareStop(reason));
  }

  /// Stops the share the moment it cannot go on where it went ([ScreenShareCoordinator.stands]).
  /// Read from the state, which every path that changes a call or the room passes through.
  void _followScreenShare(CallState next) {
    if (_screenShare.mustStopIn(next)) _askScreenShareStop(ScreenShareStopReason.callChanged);
  }

  /// The share reports every change; the state takes it from there, so what the screen shows never
  /// stands apart from the share itself.
  void _onScreenShareChanged() {
    if (!isClosed) add(const _ScreenShareChanged());
  }

  Future<void> _onScreenShareStatusChanged(_ScreenShareChanged event, Emitter<CallState> emit) async {
    final share = _screenShare.state;
    if (state.screenShare == share) return;
    emit(state.copyWith(screenShare: share));
  }

  /// Hands the captured screen to where the share goes, if it can still go there.
  Future<void> __onMutationScreenShareAttach(_CallMutationEventScreenShareAttach e, Emitter<CallState> emit) async {
    final result = await _screenShare.attach(
      e.attempt,
      state,
      connectionOf: (callId) => _callPeerConnectionManager.retrieve(callId, allowWaiting: false),
    );
    switch (result) {
      case ScreenShareAttachResult.attached || ScreenShareAttachResult.attachedWithNewVideo:
        // The far end hides a picture the call says is off (media_state), so a screen on a call's
        // sender is announced as video; the camera's own state is announced again when it stops.
        // A share that added the video sender renegotiates the call through onRenegotiationNeeded,
        // the way a camera turned on in an audio call does.
        switch (state.screenShare?.target) {
          case CallScreenShareTarget(:final callId):
            final call = state.retrieveActiveCall(callId);
            if (call != null) _sendMediaState(call, video: true);
          case RoomScreenShareTarget(invitedCallId: null):
            // The host's participants get the screen by their calls with him.
            for (final call in _roomLegs()) {
              _sendMediaState(call, video: true);
            }
          case _:
            break;
        }
      case ScreenShareAttachResult.failed:
        submitNotification(const ScreenShareFailedNotification());
      case ScreenShareAttachResult.cancelled:
        break;
    }
  }

  Future<void> __onMutationScreenShareStop(_CallMutationEventScreenShareStop e, Emitter<CallState> emit) =>
      _stopScreenShare(e.reason, emit);

  /// Stops the share: its destination takes the screen off and puts the camera back, the capture
  /// and its service are released. A call that became a video call for the share stays one, with
  /// the camera off. Nothing is said or sent for a share that is already gone.
  ///
  /// The room takes the screen off on its own queue, with a round trip to the server, and puts its
  /// camera back itself: that stop is not waited for here, and the share is over for the state at
  /// once. A call's sender is the bloc's to put back, in this queue.
  Future<void> _stopScreenShare(ScreenShareStopReason reason, Emitter<CallState> emit) async {
    final share = _screenShare.state;
    if (share == null) return;
    final notice = switch (reason) {
      ScreenShareStopReason.videoRefused => const ScreenShareVideoRefusedNotification(),
      ScreenShareStopReason.roomLost => const ScreenShareFailedNotification(),
      _ => null,
    };
    if (share.target case CallScreenShareTarget(:final callId)) {
      final stopped = await _screenShare.stop();
      if (stopped == null) return;
      if (stopped.cameraLost) {
        emit(state.copyWithMappedActiveCall(callId, (call) => call.copyWith(video: false)));
        submitNotification(const CallUserMediaErrorNotification());
      }
      final call = state.retrieveActiveCall(callId);
      if (stopped.attached && call != null && !call.wasHungUp) _sendMediaState(call, video: call.isCameraActive);
    } else {
      final hosted = share.target == const RoomScreenShareTarget();
      unawaited(
        _screenShare.stop().then((stopped) {
          if (!hosted || stopped == null || !stopped.attached || isClosed) return;
          // The legs' video goes back to the camera, or to nothing with it off.
          for (final call in _roomLegs()) {
            _sendMediaState(call, video: call.isCameraActive);
          }
        }),
      );
    }
    if (notice != null) submitNotification(notice);
  }

  /// The legs of the room this client hosts, still up.
  Iterable<ActiveCall> _roomLegs() =>
      state.activeCalls.where((call) => state.conference.isLeg(call.callId) && !call.wasHungUp);

  /// The far end answered an offer of a call whose share added video: the share stops when the
  /// answer to its own offer gives the screen no way out (the video line refused or left
  /// inactive). An answer to an earlier offer, which did not carry the line, decides nothing.
  Future<void> __onMutationScreenShareVerify(_CallMutationEventScreenShareVerify e, Emitter<CallState> emit) async {
    final sender = _screenShare.callSenderOf(e.callId);
    if (sender == null) return;
    if (await sender.videoAnswer() == ScreenShareVideoAnswer.refused) {
      _logger.warning('screenShareVerify: the far end of ${e.callId} refused the video of the screen share');
      _askScreenShareStop(ScreenShareStopReason.videoRefused);
    }
  }

  /// An offer of [callId] was refused: the share stops when that offer was the one carrying the
  /// video line it added, as the screen then has no way out.
  Future<void> _onScreenShareOfferDeclined(String callId) async {
    final sender = _screenShare.callSenderOf(callId);
    if (sender == null || !sender.awaitsVideo) return;
    if (await sender.videoOffered()) _askScreenShareStop(ScreenShareStopReason.videoRefused);
  }

  /// Re-derives [ActiveCall.videoPermissionDenied] from the live camera
  /// permission after a camera-enable attempt fails. Clears a stale hint once
  /// the user has granted access, and keeps it when permission is still denied,
  /// so the camera button never misreports the reason video is unavailable.
  Future<void> _syncVideoPermissionDenied(String callId, Emitter<CallState> emit) async {
    final denied = !(await _isCameraPermissionGranted());
    // The check awaits, so the call may have ended meanwhile; skip the emit then.
    if (state.retrieveActiveCall(callId) == null) return;
    emit(state.copyWithMappedActiveCall(callId, (call) => call.copyWith(videoPermissionDenied: denied)));
  }

  /// Live camera-permission check that never throws. A failing permission plugin
  /// (e.g. a `PlatformException`) must not break call answering or camera
  /// toggling, so the unknown case is treated as granted: we never block the
  /// flow and never raise a misleading "permission denied" hint.
  Future<bool> _isCameraPermissionGranted() async {
    try {
      return await isCameraPermissionGranted?.call() ?? true;
    } catch (e, s) {
      _logger.warning('camera permission check failed, assuming granted', e, s);
      return true;
    }
  }

  Future<void> __onMutationControlBlindTransfer(
    _CallMutationEventControlBlindTransfer e,
    Emitter<CallState> emit,
  ) async {
    // Commented out to emphasize that the check is disabled by intention
    // to not add it again in future, to see why open ticket [WT-1160]
    // final isNumberAlreadyConnected = state.activeCalls.any((call) => call.handle.value == event.number);
    // if (isNumberAlreadyConnected) {
    //   submitNotification(ActiveLineBlindTransferWarningNotification());
    //   return;
    // }

    final transferRequest = TransferRequest(
      transaction: WebtritSignalingClient.generateTransactionId(),
      line: e.line,
      callId: e.callId,
      number: e.number,
    );

    switch (await _callSignaling.send(transferRequest)) {
      // A request nothing could be handed is taken as submitted, as the
      // `await` of a null execute always took it.
      case SignalingSent() || SignalingNotSent():
        var newState = state.copyWith(minimized: false);
        newState = newState.copyWithMappedActiveCall(e.callId, (activeCall) {
          final transfer = Transfer.blindTransferTransferSubmitted(toNumber: e.number);
          return activeCall.copyWith(transfer: transfer);
        });
        emit(newState);

      // After request succesfully submitted, transfer flow will continue
      // by TransferringEvent event from anus and handled in [_CallSignalingEventTransferring]
      // that means that call transfering is now in progress
      case SignalingLost(error: NotConnectedException()):
        _logger.warning('__onMutationControlBlindTransfer: not connected, rollback and survive');
        emit(state.copyWithMappedActiveCall(e.callId, (activeCall) => activeCall.copyWith(transfer: null)));
      case SignalingLost(error: SignalingTransactionTimeoutException()):
        _logger.warning('__onMutationControlBlindTransfer: transaction timeout, rollback and survive');
        emit(state.copyWithMappedActiveCall(e.callId, (activeCall) => activeCall.copyWith(transfer: null)));
      case SignalingLost(:final error, :final stackTrace) || SignalingRefused(:final error, :final stackTrace):
        callErrorReporter.handle(error, stackTrace, '__onMutationControlBlindTransfer request error:');
    }
  }

  Future<void> __onMutationControlAttendedTransfer(
    _CallMutationEventControlAttendedTransfer e,
    Emitter<CallState> emit,
  ) async {
    final referorCall = e.referorCall;
    final replaceCall = e.replaceCall;

    // A self-referential transfer (a REFER whose Replaces points at its own
    // dialog) is never valid and the backend rejects it; drop the request
    // instead of sending it, but surface it the same way a rejected request
    // would be so a wiring regression never looks like a dead button.
    if (referorCall.callId == replaceCall.callId) {
      callErrorReporter.handle(
        StateError('attended transfer: referorCall == replaceCall (${referorCall.callId})'),
        StackTrace.current,
        '__onMutationControlAttendedTransfer request error:',
      );
      return;
    }

    // The menu offered the pair as the calls were when it was built; a second
    // tap finds the first transfer under way, and a call may have ended or
    // started to go meanwhile. Each of them would send a transfer the server
    // refuses, or a second one of a call already being handed over.
    if (!state.canHandOver(referorCall.callId, replaceCall.callId)) {
      _logger.warning(
        '__onMutationControlAttendedTransfer: ${referorCall.callId} can no longer be handed over '
        'to ${replaceCall.callId}, dropped',
      );
      return;
    }

    final transferRequest = TransferRequest(
      transaction: WebtritSignalingClient.generateTransactionId(),
      line: referorCall.line,
      callId: referorCall.callId,
      number: replaceCall.handle.normalizedValue(),
      replaceCallId: replaceCall.callId,
    );

    switch (await _callSignaling.send(transferRequest)) {
      // A request nothing could be handed is taken as submitted, as the
      // `await` of a null execute always took it.
      case SignalingSent() || SignalingNotSent():
        emit(
          state.copyWithMappedActiveCall(referorCall.callId, (activeCall) {
            final transfer = Transfer.attendedTransferTransferSubmitted(replaceCallId: replaceCall.callId);
            return activeCall.copyWith(transfer: transfer);
          }),
        );
        // The hand-over is the linked call's purpose fulfilled: from here the
        // server ends both calls, in either order, and the first of them to go
        // must not read as the second one failing and take the other off hold.
        if (state.linkedCall?.callId == replaceCall.callId) emit(state.copyWith(linkedCall: null));

      // After request succesfully submitted, transfer flow will continue
      // by TransferringEvent event from anus and handled in [_CallSignalingEventTransferring]
      // that means that call transfering is now in progress
      case SignalingLost(error: NotConnectedException()):
        _logger.warning('__onMutationControlAttendedTransfer: not connected, rollback and survive');
        emit(state.copyWithMappedActiveCall(referorCall.callId, (activeCall) => activeCall.copyWith(transfer: null)));
      case SignalingLost(error: SignalingTransactionTimeoutException()):
        _logger.warning('__onMutationControlAttendedTransfer: transaction timeout, rollback and survive');
        emit(state.copyWithMappedActiveCall(referorCall.callId, (activeCall) => activeCall.copyWith(transfer: null)));
      case SignalingLost(:final error, :final stackTrace) || SignalingRefused(:final error, :final stackTrace):
        callErrorReporter.handle(error, stackTrace, '__onMutationControlAttendedTransfer request error:');
    }
  }

  Future<void> __onMutationControlAttendedApprove(
    _CallMutationEventControlAttendedApprove e,
    Emitter<CallState> emit,
  ) async {
    final newHandle = CallkeepHandle.number(e.referTo);
    final callId = WebtritSignalingClient.generateCallId();

    final error = await callkeep.startCall(callId, newHandle, hasVideo: false, proximityEnabled: true);

    if (error != null) {
      _logger.warning('__onMutationControlAttendedApprove error: $error');
      return;
    }

    final newCall = ActiveCall(
      direction: CallDirection.outgoing,
      line: state.retrieveIdleLine() ?? _kUndefinedLine,
      callId: callId,
      handle: newHandle,
      fromReferId: e.referId,
      video: false,
      createdTime: clock.now(),
      processingStatus: CallProcessingStatus.outgoingCreatedFromRefer,
    );

    emit(state.copyWithPushActiveCall(newCall).copyWithFocusOnPlacedCall(callId).copyWith(minimized: false));
  }

  Future<void> __onMutationControlAttendedDecline(
    _CallMutationEventControlAttendedDecline e,
    Emitter<CallState> emit,
  ) async {
    final call = state.retrieveActiveCall(e.callId);
    if (call == null) return;

    try {
      final declineRequest = DeclineRequest(
        transaction: WebtritSignalingClient.generateTransactionId(),
        line: call.line,
        callId: e.callId,
        referId: e.referId,
      );

      await _callSignaling.execute(declineRequest);

      emit(
        state.copyWithMappedActiveCall(e.callId, (activeCall) {
          return activeCall.copyWith(transfer: null);
        }),
      );
    } catch (e, s) {
      callErrorReporter.handle(e, s, '__onMutationControlAttendedDecline request error:');
    }
  }

  Future<void> __onMutationSignalingIncoming(_CallMutationEventSignalingIncoming event, Emitter<CallState> emit) async {
    // A call restored from a log is answered as the caller left it: an offer
    // with video whose camera was turned off since is an audio call, the same
    // as the live media-state handler would have made it. The rule lives in
    // [ActiveCall.incomingVideo], shared with the fast path above.
    final remoteVideo = event.remoteVideo;
    final video = ActiveCall.incomingVideo(event.jsep, remoteVideo);
    final handle = CallkeepHandle.number(event.caller);
    final displayName = event.callerDisplayName;

    final error = await callkeep.reportNewIncomingCall(
      event.callId,
      handle,
      displayName: displayName,
      hasVideo: video,
      // A call offered after the end of an earlier attempt of the id is a new attempt and is not
      // refused by it; a call offered before that end, or with no offer time, stays refused.
      offeredAt: event.offeredAt,
    );

    // Check if a call instance already exists in the callkeep, which might have been added via push notifications
    // before the signaling was initialized.
    final callAlreadyExists = error == CallkeepIncomingCallError.callIdAlreadyExists;

    // Check if a call instance already exists in the callkeep, which might have been added via push notifications
    // before the signaling  was initialized. Also, check if the call status has been changed to "answered,"
    // indicating it can be triggered by pressing the answer button in the notification.
    final callAlreadyAnswered = error == CallkeepIncomingCallError.callIdAlreadyExistsAndAnswered;

    // Check if a call instance already terminated in the callkeep, which might have been added via push notifications
    // before the signaling  was initialized. Also, check if the call status has been changed to "terminated"
    // indicating it can be triggered by pressing the decline button in the notification or flutter ui.
    final callAlreadyTerminated = error == CallkeepIncomingCallError.callIdAlreadyTerminated;

    if (error != null && !callAlreadyExists && !callAlreadyAnswered && !callAlreadyTerminated) {
      // reportNewIncomingCall rejected the call with an unexpected error:
      //   - Android: callRejectedBySystem — Telecom already has a call in RINGING state
      //     (AOSP behaviour, Android 11+), or the 5 s Telecom confirmation timeout elapsed.
      //   - iOS: unknown / unentitled / internal — rare CXProvider failure on the
      //     signaling-path reportNewIncomingCall (not the VoIP-push path).
      //
      // The call was never presented to the user, so performEndCall will NOT fire.
      // Notify the server immediately so the remote party is not left ringing.
      // _callSignaling.execute returns null when disconnected - the ?. handles that safely.
      _logger.warning(
        '__onMutationSignalingIncoming: reportNewIncomingCall error=$error '
        '(callId: ${event.callId}, line: ${event.line}) — sending decline',
      );
      try {
        await _dispatchTerminationRequest(
          request: QueuedTerminationRequest(
            type: QueuedTerminationRequestType.decline,
            line: event.line,
            callId: event.callId,
          ),
          source: '__onMutationSignalingIncoming',
        );
      } catch (e, s) {
        callErrorReporter.handle(e, s, '__onMutationSignalingIncoming declineRequest error');
      }
      return;
    }

    final transfer = (event.referredBy != null && event.replaceCallId != null)
        ? InviteToAttendedTransfer(replaceCallId: event.replaceCallId!, referredBy: event.referredBy!)
        : null;

    ActiveCall? activeCall = state.retrieveActiveCall(event.callId);

    if (activeCall != null) {
      // withIncomingOffer preserves an already-stored offer when the server
      // re-delivers the IncomingCallEvent without a jsep (e.g. a state-sync
      // message after reconnect that omits the SDP). Overwriting with null
      // here would silently clear the offer and cause
      // __onCallPerformEventAnswered to time out waiting for it.
      if (event.jsep == null && activeCall.incomingOffer != null) {
        _logger.info(
          '__onMutationSignalingIncoming: keeping existing offer — '
          'incoming event has no jsep '
          'callId=${event.callId} status=${activeCall.processingStatus}',
        );
      }
      if (event.jsep != null && activeCall.incomingOffer != null) {
        _logger.info(
          '__onMutationSignalingIncoming: replacing existing offer with new one '
          'callId=${event.callId} status=${activeCall.processingStatus}',
        );
      }
      activeCall = activeCall
          .withIncomingOffer(event.jsep, line: event.line, remoteVideo: remoteVideo)
          .copyWith(handle: handle, displayName: displayName, transfer: transfer);
      emit(state.copyWithMappedActiveCall(event.callId, (_) => activeCall!));
    } else {
      activeCall = ActiveCall(
        direction: CallDirection.incoming,
        line: event.line,
        callId: event.callId,
        handle: handle,
        displayName: displayName,
        video: video,
        remoteCameraEnabled: remoteVideo,
        createdTime: clock.now(),
        transfer: transfer,
        incomingOffer: event.jsep,
        processingStatus: CallProcessingStatus.incomingFromOffer,
      );
      emit(state.copyWithPushActiveCall(activeCall));
    }

    // Ensure to continue processing call if push action(answer, decline) pressed but app was'nt active at this moment
    // typically happens on android from terminated or background state,
    // on ios it produce second call of [__onCallPerformEventAnswered] or [__onCallPerformEventEnded]
    // so make sure to guard it from race conditions
    _logger.warning(
      '__onMutationSignalingIncoming: callId=${event.callId} '
      'callAlreadyExists=$callAlreadyExists '
      'callAlreadyAnswered=$callAlreadyAnswered '
      'callAlreadyTerminated=$callAlreadyTerminated '
      'hasOffer=${event.jsep != null} '
      'status=${state.retrieveActiveCall(event.callId)?.processingStatus}',
    );

    await Future.delayed(Duration.zero);
    if (callAlreadyAnswered) add(CallControlEvent.answered(event.callId));
    if (callAlreadyTerminated) add(CallControlEvent.ended(event.callId));
  }

  Future<void> __onMutationSignalingAccepted(_CallMutationEventSignalingAccepted event, Emitter<CallState> emit) async {
    ActiveCall? call = state.retrieveActiveCall(event.callId);
    if (call == null) return;

    final initialAccept = call.acceptedTime == null;
    final outgoing = call.direction == CallDirection.outgoing;
    final jsep = event.jsep;

    if (initialAccept) {
      call = call.copyWith(processingStatus: CallProcessingStatus.connected, acceptedTime: clock.now());

      if (outgoing) {
        await _ringback.stop(event.callId);
        await callkeep.reportConnectedOutgoingCall(event.callId);
      }
    } else {
      call = call.copyWith(updating: false);
    }

    emit(state.copyWithMappedActiveCall(event.callId, (_) => call!));
    if (!initialAccept && _offerHolds.takeUnhold(event.callId)) {
      add(_CallMutationEvent.performSetHeld(event.callId, false));
    }
    // Armed before the answer is applied: none of the ways that step can bail
    // out may leave a pull without its resume.
    if (call.fromReplaces != null) _renegotiationCoordinator.pullAccepted(event.callId);

    // Queued, so the join runs after this answer has been applied to the
    // call's connection, and in turn with any merge the person asked for.
    final linked = state.linkedCall;
    if (initialAccept && linked?.callId == event.callId && linked?.purpose == LinkedCallPurpose.join) {
      add(_CallMutationEvent.linkedCallJoin(event.callId));
    }

    final peerConnection = await _callPeerConnectionManager.retrieve(event.callId);
    if (jsep != null && peerConnection != null) {
      final remoteDescription = jsep.toDescription();
      sdpSanitizer?.apply(remoteDescription);

      // An accepted event with an answer jsep is only valid when the PC is in
      // have-local-offer state. During a glare race the local offer may have
      // been rolled back in __onCallSignalingEventCallUpdating, leaving the PC in
      // stable. Applying a stale answer in stable throws a wrong-state error,
      // so skip it and rely on libwebrtc re-firing onRenegotiationNeeded once
      // the PC returns to stable.
      //
      // While an offer of ours is kept the cache cannot be trusted: a quick
      // answer can arrive before the native state event that follows
      // setLocalDescription, and skipping it would leave the native side in
      // have-local-offer. Ask the native side then.
      final cachedSignalingState = peerConnection.signalingState;
      final signalingState = _renegotiationCoordinator.hasKeptOffer(event.callId)
          ? await peerConnection.getSignalingState()
          : cachedSignalingState;
      if (remoteDescription.type == 'answer' && signalingState != RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
        _logger.warning(
          '__onMutationSignalingAccepted: skipping setRemoteDescription(answer) '
          'because signalingState=$signalingState (expected have-local-offer).',
        );
        return;
      }

      _logger.info('__onMutationSignalingAccepted answer SDP (callId=${event.callId}, initialAccept=$initialAccept)');
      _logger.infoPretty(remoteDescription.sdp, tag: '__onMutationSignalingAccepted answer SDP');

      try {
        await peerConnection.setRemoteDescription(remoteDescription);
        // Only an applied answer closes the offer/answer round; until then the
        // kept offer is what recovers the call after a signaling loss.
        if (!initialAccept && remoteDescription.type == 'answer') {
          _renegotiationCoordinator.offerCompleted(event.callId);
          _room.legNegotiation.answerApplied(event.callId);
          if (_screenShare.callSenderOf(event.callId)?.awaitsVideo ?? false) {
            add(_CallMutationEvent.screenShareVerify(event.callId));
          }
        }
        final transceivers = await peerConnection.getTransceivers();
        for (final t in transceivers) {
          final dir = await t.getDirection();
          final curDir = await t.getCurrentDirection();
          _logger.info(
            '__onMutationSignalingAccepted transceiver: mid=${t.mid} '
            'direction=$dir currentDirection=$curDir',
          );
        }
      } on String catch (e) {
        _logger.warning('__onMutationSignalingAccepted: setRemoteDescription failed ($e)');
      }
    }
  }

  /// The far end refused the offer that moves a call onto the conference
  /// codecs, after the server acknowledged it with `updating`. A failed
  /// re-INVITE leaves the session as it was (RFC 3261 14.1), so the offer is
  /// rolled back and the call stays on what it had; the move gives up and
  /// keeps the call out of the room.
  ///
  /// Only the move's offer is rolled back. Any other offer is one the
  /// connection itself asked for (a camera, an ICE restart): rolled back, the
  /// connection asks for it again at once and the far end refuses it again -
  /// a few re-INVITEs a second for as long as the call lasts (seen on the
  /// stand). Such an offer is left as it was before this handler existed.
  /// Other declining events, those of our own decline of an incoming call
  /// among them, find no offer awaiting its answer and are left too.
  Future<void> __onMutationSignalingDeclined(_CallMutationEventSignalingDeclined event, Emitter<CallState> emit) async {
    final callId = event.callId;
    await _onScreenShareOfferDeclined(callId);
    if (!_renegotiationCoordinator.awaitsAnswer(callId)) return;
    if (!_room.legNegotiation.offered(callId)) {
      _logger.warning('__onMutationSignalingDeclined: an offer of $callId was refused with ${event.code}, not a move');
      return;
    }
    _logger.warning('__onMutationSignalingDeclined: the offer of $callId was refused with ${event.code}');
    _renegotiationCoordinator.offerCompleted(callId);
    final peerConnection = await _callPeerConnectionManager.retrieve(callId, allowWaiting: false);
    if (peerConnection != null &&
        await peerConnection.getSignalingState() == RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
      try {
        await peerConnection.setLocalDescription(RTCSessionDescription('', 'rollback'));
      } catch (er) {
        _logger.warning('__onMutationSignalingDeclined: rolling back the offer of $callId failed: $er');
      }
    }
    if (state.retrieveActiveCall(callId) != null) emit(_updateSettled(callId));
    _room.legNegotiation.declined(callId, event.code);
  }

  Future<void> __onMutationSignalingHangup(_CallMutationEventSignalingHangup event, Emitter<CallState> emit) async {
    _ringback.stopUnawaited(event.callId);
    _callSignaling.cancelRequestsByCallId(event.callId);

    ActiveCall? call = state.retrieveActiveCall(event.callId);
    if (call == null && event.wasHeld) {
      // The call was here when the hangup arrived and left while this mutation waited its
      // turn: ended from this side (performEnd pops it after its own request), or by an earlier
      // hangup of the same call. Callkeep knows that end already. Reporting it as
      // missedWhileConnecting would mark a call the app held as never presented, and keep its
      // id from a transfer back.
      _logger.info('__onMutationSignalingHangup: ${event.callId} was held when the hangup arrived and is gone now');
      return;
    }
    if (call == null) {
      // The call was never registered in state - the signaling hangup won the race against
      // a still-connecting incoming call (e.g. a push->foreground handoff where the caller hung
      // up before CallBloc was seeded). Report the end to callkeep with the missedWhileConnecting
      // reason: it marks the call terminated AND flags that the app never presented this call, so a
      // late connection-state replay that re-drives reportNewIncomingCall for the same callId is
      // rejected (no ghost). The flag is specific to this never-presented case, so a transfer-back
      // (which reuses a call the app did know) is unaffected. reportEndCall does not invoke
      // performEndCall and sends no server request - signaling already terminated the call.
      // Callkeep also keeps this end for the app: a presentation of the call still on its way
      // here is dropped, and one already received is checked against it before it is shown.
      // Not awaited: the report crosses to the platform through a queue a cold start keeps
      // busy for seconds, this handler runs sequentially, and a hangup of another unknown call
      // queued behind it must be reported - and known to callkeep - without that wait.
      // A call the user declined that left state before this hangup is not one the app
      // never held: the report says so (declinedByUser), and callkeep decides what follows from it.
      final reason = event.declinedByUser
          ? CallkeepEndCallReason.declinedByUser
          : CallkeepEndCallReason.missedWhileConnecting;
      _logger.info('__onMutationSignalingHangup: ${event.callId} not in state, reporting its end as ${reason.name}');
      unawaited(
        callkeep
            .reportEndCall(event.callId, '', reason)
            .catchError(
              (Object e, StackTrace st) => _logger.warning('reportEndCall failed for ${event.callId}', e, st),
            ),
      );
      return;
    }

    if (call.wasHungUp == false) {
      call = call.copyWith(hungUpTime: clock.now());
      _addToRecents(call);
      // Publish it before the teardown awaits below: until the call is popped
      // the state is what every other queue reads, and a provisional event
      // arriving meanwhile must not treat this call as still ringing.
      emit(state.copyWithMappedActiveCall(event.callId, (_) => call!));
    }

    final code = SignalingResponseCode.values.byCode(event.code);
    if (!call.wasAccepted) _recordLinkedCallFailure(event.callId, LinkedCallFailure.fromHangup(event.code), emit);
    var endReason = CallkeepEndCallReason.remoteEnded;
    if (call.direction == CallDirection.incoming && !call.wasAccepted) {
      if (code == SignalingResponseCode.declineCall) endReason = CallkeepEndCallReason.declinedElsewhere;
      if (code == SignalingResponseCode.requestTerminated) endReason = CallkeepEndCallReason.unanswered;
      if (Platform.isAndroid && code != SignalingResponseCode.declineCall) {
        _onMissedCall(event.callId, call.displayName ?? call.handle.value);
      }
    }

    // Invoke _releaseLocalStream before disposePeerConnection to ensure that the local media tracks are stopped and released properly.
    // or there might be a record indicator stuck after call
    await _releaseLocalStream(call.localStream).catchError((e) {
      _logger.warning('__onMutationSignalingHangup: _releaseLocalStream error $e');
    });
    await _callPeerConnectionManager.disposePeerConnection(event.callId).catchError((e) {
      _logger.warning('__onMutationSignalingHangup: disposePeerConnection error $e');
    });

    _removeActiveCall(event.callId, emit);

    await callkeep.reportEndCall(event.callId, call.displayName ?? call.handle.value, endReason);
  }

  Future<void> __onMutationSignalingCallUpdating(
    _CallMutationEventSignalingCallUpdating event,
    Emitter<CallState> emit,
  ) async {
    var answer = CallUpdateAnswer.notSent;
    try {
      answer = await _answerCallUpdate(event, emit);
    } finally {
      // Also when the native call report below throws, which happens before
      // any of the handler's own error handling. With no answer taken no
      // exchange is in flight: the `updating` flag the first stage set must
      // not hold back the offer the attempt's end may release.
      if (answer != CallUpdateAnswer.acknowledged) emit(_updateSettled(event.callId));
      _endUpdateAttempt(event.attempt, answer, sendRecv: PulledCallResumer.offersSendRecv(event.jsep?.sdp));
    }
  }

  /// How an answer lost with its signaling session ended: [CallUpdateAnswer.lost]
  /// while the handshake of the next session is still to come - it decides
  /// whether the update is still owed - and [CallUpdateAnswer.notSent] once it
  /// came and did not show the update again.
  CallUpdateAnswer _answerLost() => !_callSignaling.isConnected || _renegotiationCoordinator.awaitingHandshake
      ? CallUpdateAnswer.lost
      : CallUpdateAnswer.notSent;

  /// The state once no exchange of offers of the call is in flight any more:
  /// the `updating` flag does not hold the call's own offers back.
  CallState _updateSettled(String callId) =>
      state.copyWithMappedActiveCall(callId, (call) => call.copyWith(updating: false));

  /// Ends an attempt to answer an update and does what follows from it: the
  /// update handed over again, or our own offer that waited behind it.
  /// [sendRecv] says whether the answered offer leaves the call sendrecv.
  void _endUpdateAttempt(CallUpdateAttempt attempt, CallUpdateAnswer answer, {bool sendRecv = true}) {
    final callId = attempt.callId;
    if (answer == CallUpdateAnswer.acknowledged) {
      _logger.info('_endUpdateAttempt: answer to $attempt taken');
      _renegotiationCoordinator.pullServerOfferAnswered(callId, sendRecv: sendRecv);
    } else if (answer == CallUpdateAnswer.declined) {
      _logger.info('_endUpdateAttempt: refusal of $attempt taken, the call keeps its media');
      _renegotiationCoordinator.pullServerOfferLeft(callId);
    } else {
      _logger.warning('_endUpdateAttempt: $attempt left unanswered ($answer)');
      _renegotiationCoordinator.pullServerOfferLeft(callId);
    }
    for (final step in _remoteUpdates.ended(attempt, answer)) {
      switch (step) {
        case AnswerUpdate(:final update, attempt: final again):
          _logger.warning('_endUpdateAttempt: handing $again over again, the new session still waits for it');
          _queueUpdate(update, again);
        case OfferOwn(:final callId, :final lineId):
          _logger.info('_endUpdateAttempt: making the offer of call $callId put off behind its update');
          _executeRenegotiationCommand(Renegotiate(callId, lineId));
      }
    }
  }

  /// Refuses the far end's update of [call] with [_noUsableCodec] and says
  /// how the attempt ends: [CallUpdateAnswer.declined] when the server took
  /// the refusal, what [_answerLost] says when the signaling went down with
  /// it (the update stays owed, and the next handshake hands it over again),
  /// and null when the server refused the request - an older Core, or a media
  /// server that does not know it - and the update is to be answered as
  /// before.
  ///
  /// Core acknowledges the request when it passes it on; the media server's
  /// word comes after, for the same transaction: `update_declined`, or an
  /// error. A Core that passes no word of a taken refusal on is waited for
  /// [declineUpdateReplyWait]: no error by then is the refusal taken.
  Future<CallUpdateAnswer?> _declineUpdate(ActiveCall call) async {
    _logger.warning(
      '__onMutationSignalingCallUpdating: the offer has no voice codec the person enabled - '
      'declining the update with $_noUsableCodec (callId: ${call.callId})',
    );
    final transaction = WebtritSignalingClient.generateTransactionId();
    final sentOn = _renegotiationCoordinator.connection;
    bool sessionLost() => !_callSignaling.isConnected || _renegotiationCoordinator.connection != sentOn;
    // Listening starts before the request goes: the media server's error may
    // come right behind Core's acknowledgement.
    final stop = Completer<void>();
    final reply = _callSignaling
        .responseUntil(transaction, timeout: declineUpdateReplyWait, until: stop.future)
        .then<Event?>((event) => event, onError: (Object _) => null);
    try {
      final outcome = await _callSignaling.send(
        DeclineUpdateRequest(transaction: transaction, line: call.line, callId: call.callId, code: _noUsableCodec),
      );
      switch (outcome) {
        case SignalingNotSent():
        case SignalingLost():
          _logger.warning('__onMutationSignalingCallUpdating: the refusal was lost with the signaling');
          return _answerLost();
        case SignalingRefused(:final error):
          _logger.warning(
            '__onMutationSignalingCallUpdating: the server refused the refusal ($error) - answering the update',
          );
          return null;
        case SignalingSent():
      }
      final event = await reply;
      if (event is CallErrorEvent) {
        _logger.warning(
          '__onMutationSignalingCallUpdating: the media server refused the refusal '
          '(code=${event.code} reason="${event.reason}") - answering the update',
        );
        return null;
      }
      if (event == null && sessionLost()) {
        _logger.warning('__onMutationSignalingCallUpdating: the signaling went down before the refusal was taken');
        return _answerLost();
      }
      return CallUpdateAnswer.declined;
    } finally {
      if (!stop.isCompleted) stop.complete();
    }
  }

  /// Applies the far end's offer and sends the answer. Says whether the
  /// server acknowledged the answer.
  Future<CallUpdateAnswer> _answerCallUpdate(
    _CallMutationEventSignalingCallUpdating event,
    Emitter<CallState> emit,
  ) async {
    var answer = CallUpdateAnswer.notSent;
    final handle = CallkeepHandle.number(event.caller);
    final displayName = event.callerDisplayName;
    final activeCall = state.retrieveActiveCall(event.callId);
    if (activeCall == null) return answer;

    final jsep = event.jsep;
    final remoteDescription = jsep?.toDescription();
    var forRoom = false;
    if (remoteDescription != null) {
      // A call in the room takes the room's codecs, not the person's list
      // for ordinary calls: a codec disabled there may be the one the room
      // mixes, and cutting it first would leave the leg on one it does not.
      forRoom = _takesConferenceCodecs(event.callId, remoteDescription);
      sdpSanitizer?.apply(remoteDescription, audioSettings: !forRoom);
      // Judged before the room's codecs narrow the offer: a move into a
      // conference is not refused for the room's codecs alone. An offer that
      // names a codec of the room has a voice codec for a call in it,
      // whatever the person's list for ordinary calls says.
      final offersVoice = forRoom || (sdpSanitizer?.offersVoice(remoteDescription) ?? true);
      // What this side sends is taken from the offer, not from its answer:
      // a call in the room keeps to the conference codecs only when the
      // offer is restricted to them before it is set.
      _keepConferenceCodecs(event.callId, remoteDescription, remote: true);
      _logger.infoPretty(remoteDescription.sdp, tag: '__onMutationSignalingCallUpdating received new offer SDP');
      // An offer with no voice codec the person enabled would be answered
      // with comfort noise and DTMF alone: it is refused with 488 and the
      // call stays as it was - refused before anything of the update is
      // taken, the platform's view of the call included. Only where the core
      // names the request (`decline_update` of the system info): a core
      // without it closes the signaling on it and the call would be lost, so
      // there the update is answered as before. So is one whose refusal the
      // server did not take.
      if (!offersVoice && !capabilities.isUpdateDeclineEnabled) {
        _logger.warning(
          '__onMutationSignalingCallUpdating: the offer has no voice codec the person enabled, '
          'and the core cannot refuse an update - answering it (callId: ${event.callId})',
        );
      }
      if (!offersVoice && capabilities.isUpdateDeclineEnabled) {
        final declined = await _declineUpdate(activeCall);
        if (declined != null) return declined;
      }
    }

    // The proximity flag goes only as "on". On iOS "off" switches the audio session to
    // VideoChat, whose route is the loudspeaker, so every update of the far end took a video
    // call off the earpiece the user had chosen. Android ignores the flag for a video call.
    await callkeep.reportUpdateCall(
      event.callId,
      handle: handle,
      displayName: displayName ?? activeCall.displayName,
      hasVideo: event.jsep?.hasVideo ?? activeCall.video,
      proximityEnabled: state.shouldListenToProximity ? true : null,
    );

    try {
      if (jsep != null && remoteDescription != null) {
        await state.performOnActiveCall(event.callId, (activeCall) async {
          final peerConnection = await _callPeerConnectionManager.retrieve(event.callId);
          if (peerConnection == null) {
            _logger.warning('__onMutationSignalingCallUpdating: peerConnection is null - most likely some state issue');
          } else {
            // Optimistic pre-check for glare condition. May be stale because
            // flutter_webrtc caches signalingState and updates it only when the
            // onSignalingState callback fires - not when setLocalDescription completes.
            // The try-catch below is the authoritative fallback.
            final signalingState = peerConnection.signalingState;
            if (signalingState == RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
              _logger.warning(
                '__onMutationSignalingCallUpdating: glare detected via pre-check (signalingState=$signalingState), rolling back local offer',
              );
              await peerConnection.setLocalDescription(RTCSessionDescription('', 'rollback'));
            }

            // A remote offer replaces any local offer, rolled back above or
            // below, so nothing kept for replay is valid after this point.
            _renegotiationCoordinator.offerCompleted(event.callId);

            try {
              await peerConnection.setRemoteDescription(remoteDescription);
            } on String catch (e) {
              // Glare condition: signalingState pre-check was stale (flutter_webrtc
              // caching), setLocalDescription completed on the native side but the
              // Dart-side callback had not yet fired. Roll back and retry.
              if (e.contains('have-local-offer')) {
                _logger.warning(
                  '__onMutationSignalingCallUpdating: glare detected via catch ($e), rolling back local offer and retrying',
                );
                await peerConnection.setLocalDescription(RTCSessionDescription('', 'rollback'));
                await peerConnection.setRemoteDescription(remoteDescription);
              } else {
                rethrow;
              }
            }

            // Apply policy AFTER setRemoteDescription so that any stopped transceivers
            // from a previous failed negotiation are re-activated by the remote offer
            // before addTrack runs. If addTrack runs first, it creates a duplicate
            // transceiver (RFC 8829: stopped transceivers are ineligible for reuse),
            // which causes setLocalDescription to fail with a mid mismatch.
            final localStream = activeCall.localStream;
            final hadLocalVideo = localStream?.getVideoTracks().any((t) => t.enabled) ?? false;
            if (localStream != null) {
              await peerConnectionPolicyApplier?.apply(
                peerConnection,
                hasRemoteVideo: jsep.hasVideo,
                localStream: localStream,
                frontCamera: activeCall.frontCamera,
                strategy: VideoOfferStrategy.inactiveSendrecv,
              );
            }

            // According to RFC 8829 5.6 (https://datatracker.ietf.org/doc/html/rfc8829#section-5.6),
            // localDescription should be set before sending the answer to transition into stable state.
            final localDescription = await peerConnection.createAnswer({});
            // The answer of a call in the room keeps the room's codec of the
            // offer, which this side sends: the person's list for ordinary
            // calls stays off it, as it stayed off the offer.
            sdpMunger?.apply(localDescription, audioSettings: !forRoom);
            _keepConferenceCodecs(activeCall.callId, localDescription);
            _logger.infoPretty(localDescription.sdp, tag: '__onMutationSignalingCallUpdating created answer SDP');

            await peerConnection.setLocalDescription(localDescription);

            final transaction = WebtritSignalingClient.generateTransactionId();
            final sentOn = _renegotiationCoordinator.connection;

            final acknowledgement = _callSignaling.execute(
              UpdateRequest(
                transaction: transaction,
                line: activeCall.line,
                callId: activeCall.callId,
                jsep: localDescription.toMap(),
              ),
            );
            if (acknowledgement == null) {
              // The socket went down on the way here. Nothing was sent and
              // nothing will come back for this transaction: the update stays
              // unanswered, and the handshake of the next connection hands it
              // over again.
              _logger.warning('__onMutationSignalingCallUpdating: not connected, the answer was not sent');
              answer = _answerLost();
              return;
            }
            // A completed request is not yet a taken answer: the queue
            // completes one whose connection was replaced on the way without
            // an error. Only the server's reply below says it got the answer.
            // A failure is survived only when the session that carried the
            // answer is gone: the update is still owed and the next session's
            // handshake hands it over again. On a session that lives on
            // nothing will, and the media server holds every offer of ours
            // behind the update, so the call ends.
            bool sessionLost() => !_callSignaling.isConnected || _renegotiationCoordinator.connection != sentOn;
            try {
              await acknowledgement;
            } catch (e) {
              if (!_renegotiationCoordinator.isTransientSignalingFailure(e) || !sessionLost()) rethrow;
              _logger.warning('__onMutationSignalingCallUpdating: the answer was lost with the signaling ($e)');
              answer = _answerLost();
              return;
            }

            // Some events have double comfirmation like this,
            // so lets wait for the final result to make sure the update request is processed, and only then pass mutation queue to next event
            final Event result;
            try {
              result = await _callSignaling.response(transaction, timeout: const Duration(seconds: 10));
            } on TimeoutException {
              // No reply because the session that carried the answer is gone:
              // the call is not lost, the update is still owed.
              if (!sessionLost()) rethrow;
              _logger.warning('__onMutationSignalingCallUpdating: the signaling went down before the answer was taken');
              answer = _answerLost();
              return;
            }

            _logger.info('__onMutationSignalingCallUpdating: received response for update request: $result');

            if (result is UpdatedEvent) {
              answer = CallUpdateAnswer.acknowledged;
              emit(_updateSettled(activeCall.callId));
            } else if (result is UpdatingEvent) {
              answer = CallUpdateAnswer.acknowledged;
              emit(state.copyWithMappedActiveCall(activeCall.callId, (call) => call.copyWith(updating: true)));
            } else if (result is CallErrorEvent) {
              answer = CallUpdateAnswer.refused;
              emit(_updateSettled(activeCall.callId));
              _logger.warning(
                '__onCallSignalingEventCallError: received CallErrorEvent for update request: code=${result.code} reason="${result.reason}"',
              );

              // May help to recover from the error by renegotiating the call again
              // According to sip 491 error resolution spec, randomize the delay before retrying to avoid potential collision
              final delaySeconds = 2 + Random().nextInt(8);
              Future.delayed(Duration(seconds: delaySeconds), () => _scheduleIceRestart(activeCall.callId));
              _logger.info('__onCallSignalingEventCallError: dispatch renegotiation after (delay: $delaySeconds)');
            } else {
              throw result;
            }

            if (!hadLocalVideo && localStream?.getVideoTracks().firstOrNull?.enabled == false) {
              emit(
                state.copyWithMappedActiveCall(event.callId, (activeCall) {
                  return activeCall.copyWith(localStream: localStream, video: false);
                }),
              );
            }
          }
        });
      }
    } catch (e, s) {
      callErrorReporter.handle(e, s, '__onMutationSignalingCallUpdating && jsep error:');
      _callPeerConnectionManager.completeError(event.callId, e);
      add(_ResetStateEvent.completeCall(event.callId));
    }
    return answer;
  }

  /// Performs a safe renegotiation by first checking if the active call and peer connection still exist before proceeding and no "updating" state is detected on the call.
  ///
  /// Designed to be triggered in response to the `onRenegotiationNeeded` or manually for scenarios like:
  /// - boost call recovery after network switch
  ///   (currently WebRTC built-in detector triggers after 10-15s, better to synchronize it with our signaling reconnection)
  /// - force renegotiation after double network
  ///   (when device had poor GSM, and then WIFI connected as second interface
  ///   but WebRTC prefer stay on GSM network interface instead of switching to WIFI, so we can trigger renegotiation to make WebRTC switch to WIFI)
  /// - if "STALLED" rtp traffic is detected
  ///   (of something unexpected happens with RTP stream, will be good to try to recorer it with renegotiation)
  /// - you name it..
  Future<void> __onMutationRenegotiate(_CallMutationEventRenegotiate e, Emitter<CallState> emit) async {
    // The media server holds every offer of ours back behind an offer of the
    // far end we have not answered; this one is made once that is settled.
    if (_remoteUpdates.putOffOffer(e.callId, e.lineId)) {
      _logger.info('__onMutationRenegotiate: an offer of the far end is not answered yet, renegotiation put off');
      return;
    }

    final pc = await _callPeerConnectionManager.retrieve(e.callId);
    if (pc == null) {
      _logger.info('__onMutationRenegotiate: pc disposed, skipping renegotiation');
      return;
    }

    // pc.signalingState is a Dart-side cache populated only after the first
    // native state event. On a freshly created PC the event may not have
    // arrived yet; force a platform round-trip in that case so the guard
    // gets the real native state instead of guessing what null means.
    // A kept offer makes the cache untrustworthy too: it is updated only after
    // setLocalDescription has completed natively, so a reconnect that follows
    // a transport failure quickly can still read stable while the native side
    // is in have-local-offer. Creating another offer then would fail in the
    // wrong state and end the call this replay is meant to keep.
    var pendingOffer = _renegotiationCoordinator.replayableOffer(e.callId);
    final cachedSigState = pc.signalingState;
    var sigState = (cachedSigState == null || pendingOffer != null) ? await pc.getSignalingState() : cachedSigState;
    _logger.info('__onMutationRenegotiate: sigState=$sigState (cache=$cachedSigState)');
    if (_room.legNegotiation.takeBackSkipped(e.callId)) {
      _logger.info(
        '__onMutationRenegotiate: the move\'s offer of ${e.callId} was answered after all, nothing to take back',
      );
      return;
    }
    if (_room.legNegotiation.takesBack(e.callId)) {
      // The answer to the move's offer never came. Waiting on stays updating
      // for good; rolled back, the call is usable again, and since the server
      // may have applied the answer that was lost, the two ends are brought
      // back to one description with a fresh offer below. That offer is
      // sendrecv, so a held call is held again once it is answered.
      _logger.warning('__onMutationRenegotiate: taking back the move\'s offer of ${e.callId}, its answer did not come');
      if (await pc.getSignalingState() == RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
        try {
          await pc.setLocalDescription(RTCSessionDescription('', 'rollback'));
        } catch (er) {
          _logger.warning('__onMutationRenegotiate: rolling back the move\'s offer of ${e.callId} failed: $er');
        }
      }
      _renegotiationCoordinator.offerCompleted(e.callId);
      _renegotiationCoordinator.updatingSettled(e.callId);
      emit(_updateSettled(e.callId));
      if (state.retrieveActiveCall(e.callId)?.held ?? false) _room.legNegotiation.holdAfterResync(e.callId);
      pendingOffer = null;
      sigState = await pc.getSignalingState();
    }
    if (pendingOffer != null && _room.legNegotiation.withdrawsKeptOffer(e.callId)) {
      _logger.info(
        '__onMutationRenegotiate: withdrawing the offer kept for ${e.callId} to move it to the conference codecs',
      );
      if (sigState == RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
        try {
          await pc.setLocalDescription(RTCSessionDescription('', 'rollback'));
        } catch (er) {
          _logger.warning('__onMutationRenegotiate: rolling back the kept offer of ${e.callId} failed: $er');
        }
      }
      _renegotiationCoordinator.offerCompleted(e.callId);
      pendingOffer = null;
      sigState = await pc.getSignalingState();
    }
    final canReplayPendingOffer = pendingOffer != null && sigState == RTCSignalingState.RTCSignalingStateHaveLocalOffer;
    if (sigState != RTCSignalingState.RTCSignalingStateStable && !canReplayPendingOffer) {
      _logger.fine(() => '__onMutationRenegotiate: pc signalingState is $sigState, skipping renegotiation');
      return;
    }

    // Look up the active call up-front so we can gate the createOffer constraints
    // on the actual media policy (audio-only vs video). The existing null/state
    // guards below still run after the offer to preserve the original race semantics.
    final renegotiateCall = state.retrieveActiveCall(e.callId);
    final renegotiateHasVideo = renegotiateCall?.video ?? false;

    // Pass explicit OfferToReceive* constraints so the underlying flutter-webrtc
    // layer does not silently add a recvonly video transceiver as a side-effect
    // of createOffer({}) for an audio-only call. Without this, an audio-only
    // restoration produces a BUNDLE 0 1 offer (m=audio + m=video recvonly), and
    // the next renegotiate cycle drifts the mids to 2/3 — which Janus then
    // answers with mid:0 and libwebrtc rejects on mid mismatch, killing audio.
    final offerCandidate = canReplayPendingOffer
        ? pendingOffer
        : await pc.createOffer(<String, dynamic>{
            'mandatory': <String, dynamic>{
              'OfferToReceiveAudio': !await pc.heldByOffer(),
              'OfferToReceiveVideo': renegotiateHasVideo,
            },
            'optional': <dynamic>[],
          });

    // Note: prepare all asychronous info before checking synchrounous state below
    // to avoid races as possible,
    // for example:
    // - while [await _callPeerConnectionManager.retrieve, await pc.createOffer], activeCall.updating or signalingConnected can be changed

    final activeCall = state.retrieveActiveCall(e.callId);
    if (activeCall == null) {
      _logger.info('__onMutationRenegotiate: activeCall disposed, skipping renegotiation');
      return;
    }

    if (activeCall.line == null || activeCall.line == _kUndefinedLine) {
      _logger.info('__onMutationRenegotiate: activeCall line is ${activeCall.line}, skipping renegotiation');
      return;
    }

    if (activeCall.processingStatus.hasPeerConnectionReady == false) {
      _logger.info(
        '__onMutationRenegotiate: activeCall processingStatus is ${activeCall.processingStatus}, skipping renegotiation',
      );
      return;
    }

    // Warning, this code block will executes even in case when app has no connection at all
    // Example1:
    // user turn off all network interfaces >> __onPeerConnectionEventIceConnectionStateChanged >> RTCIceConnectionStateFailed >> peerConnection.restartIce() >> onRenegotiationNeeded >> __onMutationRenegotiate
    //
    // so its important to prevent it from creating new offer and send it to nowhere or it will lead to hasLocalOffer stuck.
    // Dont forget to invoke __onMutationRenegotiate manualy when signaling reconnected to make sure the new offer will be sended
    //
    final signalingConnected = state.isSignalingEstablished;
    if (!signalingConnected) {
      _logger.info('__onMutationRenegotiate: signaling not connected, skipping renegotiation');
      return;
    }

    // If call already in updating state, mostly by remote renegetiation, hold, transfer etc..
    // skip it but schedule another renegotiation in 1 second later to ensure the pending one is finished
    if (activeCall.updating) {
      if (!_renegotiationCoordinator.isUpdatingStale(e.callId)) {
        final command = await _renegotiationCoordinator.retryAfterUpdating(e.callId, e.lineId);
        _logger.info('__onMutationRenegotiate: activeCall is updating, retrying renegotiation');
        _executeRenegotiationCommand(command);
        return;
      }
      // The reply that would clear the flag is lost; waiting longer would
      // keep this call from renegotiating for the rest of its life.
      _logger.warning('__onMutationRenegotiate: updating flag is stale for callId=${e.callId}, clearing it');
      emit(_updateSettled(activeCall.callId));
    }
    _renegotiationCoordinator.updatingSettled(e.callId);

    try {
      final offer = offerCandidate;
      if (!canReplayPendingOffer) {
        sdpMunger?.apply(offer);
        _keepConferenceCodecs(e.callId, offer);
        _logger.infoPretty(offer.sdp, tag: 'onRenegotiationNeeded offer SDP (callId=${e.callId}):');
        await pc.setLocalDescription(offer);
        _room.legNegotiation.offerSent(e.callId);
      } else {
        _logger.info('__onMutationRenegotiate: replaying the pending local offer for callId=${e.callId}');
      }

      final transaction = WebtritSignalingClient.generateTransactionId();

      final updateRequest = UpdateRequest(
        transaction: transaction,
        line: activeCall.line,
        callId: e.callId,
        jsep: offer.toMap(),
      );
      await _callSignaling.execute(updateRequest);

      // Some events have double comfirmation like this,
      // so lets wait for the final result to make sure the update request is processed, and only then pass mutation queue to next event
      final result = await _callSignaling.response(transaction, timeout: const Duration(seconds: 10));

      _logger.info('__onMutationSignalingCallUpdating: received response for update request: $result');

      if (result is CallErrorEvent &&
          _room.legNegotiation.offerFailed(e.callId, result.code) == RoomOfferError.rollBack) {
        // Sent again it would be turned down again, or move the call for a
        // room nobody waits for: the call goes back to what it had.
        _logger.warning(
          '__onMutationRenegotiate: the move of ${e.callId} to the conference codecs failed: code=${result.code} reason="${result.reason}"',
        );
        try {
          await pc.setLocalDescription(RTCSessionDescription('', 'rollback'));
        } catch (er) {
          _logger.warning('__onMutationRenegotiate: rolling back the offer of ${e.callId} failed: $er');
        }
        _renegotiationCoordinator.offerCompleted(e.callId);
        emit(_updateSettled(activeCall.callId));
        return;
      }
      if (result is UpdatedEvent) {
        _renegotiationCoordinator.offerCompleted(e.callId);
        emit(_updateSettled(activeCall.callId));
        // Not only during a move: the offer that resyncs a taken-back held
        // call may be answered this way too.
        final stable = await pc.getSignalingState() == RTCSignalingState.RTCSignalingStateStable;
        _room.legNegotiation.updated(e.callId, stable: stable);
      } else if (result is UpdatingEvent) {
        // Only an interim acknowledgement: the answer comes later through the
        // accepted event, so the offer stays kept until then.
        _renegotiationCoordinator.awaitAnswer(e.callId, offerCandidate);
        emit(state.copyWithMappedActiveCall(activeCall.callId, (call) => call.copyWith(updating: true)));
        _room.legNegotiation.acknowledged(e.callId);
      } else if (result is CallErrorEvent) {
        _logger.warning(
          '__onCallSignalingEventCallError: received CallErrorEvent for update request: code=${result.code} reason="${result.reason}"',
        );

        emit(_updateSettled(activeCall.callId));
        // May help to recover from the error by renegotiating the call again
        // According to sip 491 error resolution spec, randomize the delay before retrying to avoid potential collision
        //
        // The rejected offer is still installed: nothing has answered or rolled
        // it back, so the peer connection stays in have-local-offer and a fresh
        // offer could not be made. The retry sends this same offer again.
        final delaySeconds = 2 + Random().nextInt(8);
        _renegotiationCoordinator.keepOffer(
          e.callId,
          offerCandidate,
          signalingConnected: true,
          retryDelay: Duration(seconds: delaySeconds),
        );
        _logger.info('__onCallSignalingEventCallError: dispatch renegotiation after (delay: $delaySeconds)');
      } else {
        throw result;
      }
    } catch (er, st) {
      if (_renegotiationCoordinator.isTransientSignalingFailure(er)) {
        _renegotiationCoordinator.keepOffer(e.callId, offerCandidate, signalingConnected: state.isSignalingEstablished);
        _logger.warning('__onMutationRenegotiate: ${er.runtimeType}, keeping the pending offer for callId=${e.callId}');
        return;
      }
      _renegotiationCoordinator.offerCompleted(e.callId);
      callErrorReporter.handle(er, st, '__onMutationRenegotiate failed for callId=${e.callId}');
      _callPeerConnectionManager.completeError(activeCall.callId, er, st);
      add(_ResetStateEvent.completeCall(activeCall.callId));
    }
  }

  Future<void> __onMutationTrickleIce(_CallMutationEventTrickleIce event, Emitter<CallState> emit) async {
    final callId = event.callId;

    final activeCall = state.retrieveActiveCall(callId);
    if (activeCall == null) return;
    if (activeCall.wasHungUp) return;

    try {
      final iceTrickleRequest = IceTrickleRequest(
        transaction: WebtritSignalingClient.generateTransactionId(),
        line: activeCall.line,
        candidate: event.candidate.toMap(),
      );
      try {
        await _callSignaling.execute(iceTrickleRequest);
      } catch (e) {
        if (!_renegotiationCoordinator.isTransientSignalingFailure(e)) rethrow;
        // A call that is up loses nothing it cannot get back: the ICE restart that
        // follows the reconnect gathers and sends a fresh set. A call still being
        // set up is not renegotiated on reconnect, so there only the two losses
        // this handler always let through keep it.
        final connected = state.retrieveActiveCall(callId)?.processingStatus == CallProcessingStatus.connected;
        if (!connected && e is! NotConnectedException && e is! SignalingTransactionTimeoutException) rethrow;
        _logger.warning('__onMutationTrickleIce: ${e.runtimeType}, let call survive');
      }
    } catch (e, stackTrace) {
      callErrorReporter.handle(e, stackTrace, '__onMutationTrickleIce error');
      _callPeerConnectionManager.completeError(callId, e, stackTrace);
      add(_ResetStateEvent.completeCall(callId));
    }
  }

  Future<void> __onMutationIceGatheringComplete(
    _CallMutationEventIceGatheringComplete event,
    Emitter<CallState> emit,
  ) async {
    final callId = event.callId;
    final activeCall = state.retrieveActiveCall(callId);
    if (activeCall == null) return;
    if (activeCall.wasHungUp) return;

    try {
      final iceTrickleRequest = IceTrickleRequest(
        transaction: WebtritSignalingClient.generateTransactionId(),
        line: activeCall.line,
        candidate: null,
      );
      try {
        await _callSignaling.execute(iceTrickleRequest);
      } catch (e) {
        if (!_renegotiationCoordinator.isTransientSignalingFailure(e)) rethrow;
        // A call that is up loses nothing it cannot get back: the ICE restart that
        // follows the reconnect gathers and sends a fresh set. A call still being
        // set up is not renegotiated on reconnect, so there only the two losses
        // this handler always let through keep it.
        final connected = state.retrieveActiveCall(callId)?.processingStatus == CallProcessingStatus.connected;
        if (!connected && e is! NotConnectedException && e is! SignalingTransactionTimeoutException) rethrow;
        _logger.warning('__onMutationIceGatheringComplete: ${e.runtimeType}, let call survive');
      }
    } catch (e, stackTrace) {
      callErrorReporter.handle(e, stackTrace, '__onMutationIceGatheringComplete error');
      _callPeerConnectionManager.completeError(callId, e, stackTrace);
      add(_ResetStateEvent.completeCall(callId));
    }
  }

  Future<void> __onMutationIceConnectionFailed(
    _CallMutationEventIceConnectionFailed event,
    Emitter<CallState> emit,
  ) async {
    try {
      final activeCall = state.retrieveActiveCall(event.callId);
      if (activeCall == null) return;
      if (activeCall.wasHungUp) return;

      final peerConnection = await _callPeerConnectionManager.retrieve(event.callId);
      if (peerConnection == null) return;
      final pcState = peerConnection.signalingState;
      _logger.warning('__onMutationIceConnectionFailed: ICE failed, pcState: $pcState');
      if (pcState == RTCSignalingState.RTCSignalingStateStable) {
        // Will trigger [onPeerConnectionEventRenegotiationNeeded]
        // No need to create and send a new offer here, as the renegotiation flow will handle that.
        await peerConnection.restartIce();
      }
    } catch (e, stackTrace) {
      callErrorReporter.handle(e, stackTrace, '__onMutationIceConnectionFailed error');
    }
  }

  Future<void> __onMutationRestartIce(_CallMutationEventRestartIce event, Emitter<CallState> emit) async {
    final activeCall = state.retrieveActiveCall(event.callId);
    if (activeCall == null) {
      _logger.warning('__onMutationRestartIce: active call not found, skipping ICE restart');
      return;
    }

    if (activeCall.processingStatus.hasPeerConnectionReady == false) {
      _logger.warning('__onMutationRestartIce: call is not in connected state, skipping ICE restart');
      return;
    }

    final pc = await _callPeerConnectionManager.retrieve(event.callId);
    if (pc == null) {
      _logger.warning('__onMutationRestartIce: peer connection not found, skipping ICE restart');
      return;
    }
    _logger.info('__onMutationRestartIce: restarting ICE for call ${event.callId}');
    pc.restartIce();
  }

  /// Handles an incoming Janus `slowlink` event: surfaces a transient
  /// network-quality indicator on the call and (re)arms the auto-hide timer.
  /// A real ICE failure ([iceConnectionIssue]) takes precedence and suppresses it.
  Future<void> __onMutationSlowlinkDetected(_CallMutationEventSlowlinkDetected event, Emitter<CallState> emit) async {
    final activeCall = state.retrieveActiveCall(event.callId);
    if (activeCall == null) return;
    if (activeCall.iceConnectionIssue != null) return;

    final hits = (_slowlinkHits[event.callId] ?? 0) + 1;
    _slowlinkHits[event.callId] = hits;

    final quality = CallNetworkQuality(
      severity: CallNetworkQualitySeverity.fromSlowlink(hits: hits, lost: event.lost),
      uplink: event.uplink,
      media: event.media,
    );
    emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(networkQuality: quality)));

    _slowlinkDebounce.schedule(event.callId, () => add(_CallMutationEvent.slowlinkCleared(event.callId)));
  }

  /// Slowlink events stopped arriving: show the brief "recovered" confirmation,
  /// then arm a final timer to hide the indicator entirely.
  Future<void> __onMutationSlowlinkCleared(_CallMutationEventSlowlinkCleared event, Emitter<CallState> emit) async {
    final activeCall = state.retrieveActiveCall(event.callId);
    final quality = activeCall?.networkQuality;
    if (quality == null || quality.recovered) return;

    emit(
      state.copyWithMappedActiveCall(
        event.callId,
        (call) => call.copyWith(networkQuality: quality.copyWith(recovered: true)),
      ),
    );

    _slowlinkDebounce.schedule(event.callId, () => add(_CallMutationEvent.slowlinkHidden(event.callId)));
  }

  /// Removes the network-quality indicator after the recovered confirmation.
  Future<void> __onMutationSlowlinkHidden(_CallMutationEventSlowlinkHidden event, Emitter<CallState> emit) async {
    _slowlinkHits.remove(event.callId);
    final activeCall = state.retrieveActiveCall(event.callId);
    if (activeCall?.networkQuality == null) return;
    emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(networkQuality: null)));
  }

  Future<void> __onMutationRestoreCall(_CallMutationEventRestoreCall event, Emitter<CallState> emit) async {
    final activeCall = state.retrieveActiveCall(event.callId);
    if (activeCall == null) return;

    final direction = activeCall.direction;
    final handle = activeCall.handle;
    final displayName = activeCall.displayName;
    final video = activeCall.video;

    // CallKit keeps one call live: a call answered or started beside a live
    // one that is not on hold makes the system end that one (performEndCall).
    // The calls restored before this one are held first.
    await Future.forEach(state.otherCallIdsToHold(event.callId), (String callId) async {
      await callkeep.setHeld(callId, onHold: true);
    });

    if (direction == CallDirection.incoming) {
      final reportError = await callkeep.reportNewIncomingCall(
        event.callId,
        handle,
        displayName: displayName,
        hasVideo: video,
      );

      final acceptableReportErrors = {
        null,
        CallkeepIncomingCallError.callIdAlreadyExists,
        CallkeepIncomingCallError.callIdAlreadyExistsAndAnswered,
      };

      _logger.warning(
        '__onMutationRestoreCall: reportNewIncomingCall result=$reportError '
        'callId=${event.callId} hasOffer=${activeCall.incomingOffer != null} '
        'alreadyAnswered=${reportError == CallkeepIncomingCallError.callIdAlreadyExistsAndAnswered}',
      );

      if (!acceptableReportErrors.contains(reportError)) {
        _logger.warning('__onMutationRestoreCall: reportNewIncomingCall returned $reportError, aborting');
        add(_ResetStateEvent.completeCall(event.callId));
        return;
      }

      if (reportError == null || reportError == CallkeepIncomingCallError.callIdAlreadyExists) {
        final answerError = await callkeep.answerCall(event.callId);
        if (answerError != null) {
          _logger.warning('__onMutationRestoreCall: answerCall error: $answerError, aborting');
          add(_ResetStateEvent.completeCall(event.callId));
          return;
        }
      }
    } else {
      final startCallError = await callkeep.startCall(
        event.callId,
        handle,
        displayNameOrContactIdentifier: displayName,
        hasVideo: video,
        proximityEnabled: !video,
      );
      if (startCallError != null) {
        _logger.warning('__onMutationRestoreCall: startCall error: $startCallError');
      }
    }

    MediaStream? localStream;
    RTCPeerConnection? peerConnection;

    try {
      localStream = await userMediaBuilder.build(video: video, frontCamera: activeCall.frontCamera);
      peerConnection = await _createPeerConnection(event.callId, event.line);
      await Future.forEach(localStream.getTracks(), (t) => peerConnection!.addTrack(t, localStream!));

      emit(
        state.copyWithMappedActiveCall(
          event.callId,
          (c) => c.copyWith(
            localStream: localStream,
            processingStatus: CallProcessingStatus.connected,
            acceptedTime: event.acceptedTime,
          ),
        ),
      );
      await _onVideoStreamReady(event.callId);
      localStream = null;

      if (event.held) {
        await peerConnection.holdByOffer();
        emit(state.copyWithMappedActiveCall(event.callId, (c) => c.copyWith(held: true)));
      }

      _callPeerConnectionManager.complete(event.callId, peerConnection);
      peerConnection = null;

      // An update the far end sent while the app was gone is answered on the
      // new connection; an offer of our own would wait behind it at the
      // media server, unanswered, for as long as the update does.
      final pending = event.pendingUpdate;
      final attempt = pending == null ? null : _remoteUpdates.restoredWith(pending.event, pending.ordinal, event.line);
      if (attempt != null) {
        _logger.warning('__onMutationRestoreCall: answering the unanswered $attempt');
        _queueUpdate(pending!.event, attempt);
      } else {
        add(_PeerConnectionEvent.renegotiationNeeded(event.callId, event.line));
      }

      // In CallKit as well; held by its offer, the call sends no hold for it.
      if (event.held) {
        final error = await callkeep.setHeld(event.callId, onHold: true);
        if (error != null) _logger.warning('__onMutationRestoreCall: CallKit hold of ${event.callId} failed: $error');
      }
    } catch (e, stackTrace) {
      localStream?.getTracks().forEach((t) => t.stop());
      await _releaseLocalStream(localStream);
      await peerConnection?.dispose();
      _callPeerConnectionManager.completeError(event.callId, e, stackTrace);
      add(_ResetStateEvent.completeCall(event.callId));
      callErrorReporter.handle(e, stackTrace, '__onMutationRestoreCall error:');
    }
  }

  // processing peer connection events

  Future<void> _onPeerConnectionEvent(_PeerConnectionEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _PeerConnectionEventSignalingStateChanged() => __onPeerConnectionEventSignalingStateChanged(event, emit),
      _PeerConnectionEventConnectionStateChanged() => __onPeerConnectionEventConnectionStateChanged(event, emit),
      _PeerConnectionEventIceGatheringStateChanged() => __onPeerConnectionEventIceGatheringStateChanged(event, emit),
      _PeerConnectionEventIceConnectionStateChanged() => __onPeerConnectionEventIceConnectionStateChanged(event, emit),
      _PeerConnectionEventIceCandidateIdentified() => __onPeerConnectionEventIceCandidateIdentified(event, emit),
      _PeerConnectionEventStreamAdded() => __onPeerConnectionEventStreamAdded(event, emit),
      _PeerConnectionEventStreamRemoved() => __onPeerConnectionEventStreamRemoved(event, emit),
      _PeerConnectionEventRenegotiationNeeded() => __onPeerConnectionEventRenegotiationNeeded(event, emit),
    };
  }

  Future<void> __onPeerConnectionEventSignalingStateChanged(
    _PeerConnectionEventSignalingStateChanged event,
    Emitter<CallState> emit,
  ) async {}

  Future<void> __onPeerConnectionEventConnectionStateChanged(
    _PeerConnectionEventConnectionStateChanged event,
    Emitter<CallState> emit,
  ) async {}

  Future<void> __onPeerConnectionEventRenegotiationNeeded(
    _PeerConnectionEventRenegotiationNeeded event,
    Emitter<CallState> emit,
  ) async {
    _logger.info('__onPeerConnectionEventRenegotiationNeeded: ${event.callId}');
    add(_CallMutationEvent.renegotiate(event.callId, event.lineId));
  }

  Future<void> __onPeerConnectionEventIceGatheringStateChanged(
    _PeerConnectionEventIceGatheringStateChanged event,
    Emitter<CallState> emit,
  ) async {
    if (event.state == RTCIceGatheringState.RTCIceGatheringStateGathering) {
      emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(iceCandidates: const [])));
    } else if (event.state == RTCIceGatheringState.RTCIceGatheringStateComplete) {
      add(_CallMutationEvent.iceGatheringComplete(event.callId));
    }
  }

  Future<void> __onPeerConnectionEventIceConnectionStateChanged(
    _PeerConnectionEventIceConnectionStateChanged event,
    Emitter<CallState> emit,
  ) async {
    final activeCall = state.retrieveActiveCall(event.callId);
    if (activeCall == null) return;

    if (event.state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
      add(_CallMutationEvent.iceConnectionFailed(event.callId));

      // Additional error processing for diagnostics
      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity.any((c) => c != ConnectivityResult.none)) {
        final diagnosis = IceFailureDiagnosis(
          candidates: activeCall.iceCandidates,
          connectivity: connectivity,
          rtcConfiguration: await _rtcConfigurationOf(activeCall.callId),
        );
        _logger.warning(
          '__onMutationIceConnectionFailed: candidates - ${diagnosis.candidatesSummary}, turn=${diagnosis.turnOffer}, '
          'issue=${diagnosis.issue.name}, finding=${diagnosis.finding?.name}',
        );
        diagnosis.report();
        if (diagnosis.finding case final finding?) onIceFailureFound?.call(finding, diagnosis.eventParameters);

        emit(
          state.copyWithMappedActiveCall(
            activeCall.callId,
            (call) => call.copyWith(iceConnectionIssue: diagnosis.issue),
          ),
        );
      }
    } else {
      emit(state.copyWithMappedActiveCall(event.callId, (call) => call.copyWith(iceConnectionIssue: null)));
    }
  }

  /// The configuration the call's peer connection was created with, or null
  /// when the connection is gone or was never built.
  ///
  /// Read from the connection rather than resolved again: what matters to the
  /// diagnosis is what this call was given, not what the next one would get.
  Future<Map<String, dynamic>?> _rtcConfigurationOf(String callId) async {
    try {
      return (await _callPeerConnectionManager.retrieve(callId, allowWaiting: false))?.getConfiguration;
    } catch (e, s) {
      _logger.fine('_rtcConfigurationOf($callId): not available', e, s);
      return null;
    }
  }

  Future<void> __onPeerConnectionEventIceCandidateIdentified(
    _PeerConnectionEventIceCandidateIdentified event,
    Emitter<CallState> emit,
  ) async {
    if (iceFilter?.filter(event.candidate) == true) {
      _logger.fine('__onPeerConnectionEventIceCandidateIdentified: skip by iceFiler');
      return;
    }

    emit(
      state.copyWithMappedActiveCall(
        event.callId,
        (call) => call.copyWith(iceCandidates: [...call.iceCandidates, event.candidate]),
      ),
    );
    add(_CallMutationEvent.trickleIce(event.callId, event.candidate));
  }

  Future<void> __onPeerConnectionEventStreamAdded(
    _PeerConnectionEventStreamAdded event,
    Emitter<CallState> emit,
  ) async {
    // A stream arriving on a connection that is to carry nothing - a leg, or a
    // call the room released and nobody resumed - comes up silent: the rule is
    // asked again rather than remembered, because the stream is new.
    if (!state.audioFor(event.callId).audible) {
      for (final track in event.stream.getAudioTracks()) {
        track.enabled = false;
      }
    }
    final currentStream = state.retrieveActiveCall(event.callId)?.remoteStream;
    final sameRef = identical(currentStream, event.stream);
    _logger.info(
      '__onPeerConnectionEventStreamAdded: callId=${event.callId} '
      'streamId=${event.stream.id} '
      'videoTracks=${event.stream.getVideoTracks().length} '
      'sameRef=$sameRef',
    );

    // When onAddTrack fires with the same stream reference (existing stream gains
    // a new video track during renegotiation), the Freezed equality check on
    // ActiveCall would consider the state unchanged and skip the emit, leaving the
    // RTCVideoRenderer subscribed to the old track. Clear remoteStream first to
    // force a reference change that triggers renderer refresh.
    if (sameRef) {
      emit(
        state.copyWithMappedActiveCall(event.callId, (activeCall) {
          return activeCall.copyWith(remoteStream: null);
        }),
      );
    }

    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        return activeCall.copyWith(remoteStream: event.stream);
      }),
    );
  }

  Future<void> __onPeerConnectionEventStreamRemoved(
    _PeerConnectionEventStreamRemoved event,
    Emitter<CallState> emit,
  ) async {
    emit(
      state.copyWithMappedActiveCall(event.callId, (activeCall) {
        final prevStream = activeCall.remoteStream;
        if (prevStream != null && prevStream.id == event.stream.id) {
          return activeCall.copyWith(remoteStream: null);
        }
        return activeCall;
      }),
    );
  }

  // procession call screen events

  Future<void> _onCallScreenEvent(CallScreenEvent event, Emitter<CallState> emit) {
    return switch (event) {
      _CallScreenEventDidPush() => __onCallScreenEventDidPush(event, emit),
      _CallScreenEventDidPop() => __onCallScreenEventDidPop(event, emit),
    };
  }

  Future<void> __onCallScreenEventDidPush(_CallScreenEventDidPush event, Emitter<CallState> emit) async {
    final hasActiveCalls = state.activeCalls.isNotEmpty;
    var newState = state.copyWith(minimized: false);

    if (hasActiveCalls) {
      newState = newState.copyWithMappedActiveCalls((activeCall) {
        final transfer = activeCall.transfer;
        if (transfer != null && transfer is BlindTransferInitiated) {
          return activeCall.copyWith(transfer: null);
        } else {
          return activeCall;
        }
      });

      emit(newState);

      final currentCall = state.activeCalls.current;

      // Not a reaction to the screen: an incoming call is reported to callkeep without a
      // proximity flag, and Android keeps the sensor off for a call that has none. The call
      // screen opening is the first moment every call passes through, so the flag is set
      // here; a call that already carries it is told the same value again.
      //
      // Only "on" is sent. On iOS "off" switches the audio session to VideoChat, whose route
      // is the loudspeaker, so a video call the user had moved to the earpiece went back to
      // the speaker each time its screen was opened again. Android ignores the flag for a
      // video call, so nothing is lost there by not sending it.
      if (state.shouldListenToProximity) {
        await callkeep.reportUpdateCall(currentCall.callId, proximityEnabled: true);
      }

      final device = _speakerOnMinimize.onCallScreenReturned(
        callId: currentCall.callId,
        current: state.shownAudioDevice,
      );
      if (device != null) add(CallControlEvent.audioDeviceSet(currentCall.callId, device));
    } else {
      _logger.warning('__onCallScreenEventDidPush: activeCalls is empty');
    }
  }

  Future<void> __onCallScreenEventDidPop(_CallScreenEventDidPop event, Emitter<CallState> emit) async {
    final shouldMinimize = state.activeCalls.isNotEmpty;
    _logger.info('__onCallScreenEventDidPop: shouldMinimize: $shouldMinimize');

    if (shouldMinimize) {
      emit(state.copyWith(minimized: true));

      // The proximity sensor is not touched for it. The audio device is, when the deployment
      // or the person asked for the loudspeaker on a call whose screen is away.
      final currentCall = state.activeCalls.current;
      final device = _speakerOnMinimize.onCallScreenLeft(
        callId: currentCall.callId,
        video: currentCall.video,
        current: state.shownAudioDevice,
        available: state.availableAudioDevices,
      );
      if (device != null) add(CallControlEvent.audioDeviceSet(currentCall.callId, device));
    }
  }

  void _onConfigEvent(CallConfigEvent event, Emitter<CallState> emit) {
    switch (event) {
      case _CallConfigEventUpdated(monitorCheckInterval: final interval):
        _logger.info('Updating CallPeerConnectionManager configuration: monitorCheckInterval=$interval');
        _callPeerConnectionManager.updateConfig(monitorCheckInterval: interval);
    }
  }

  // SignalingModule event handlers (called from stream subscription in constructor)

  void _handleHandshakeReceived(StateHandshake stateHandshake) async {
    // The connection this handshake belongs to: a reconnect while its callkeep
    // reads are in flight makes it stale for the renegotiation below.
    final connection = _renegotiationCoordinator.connection;
    // Before anything below is awaited: an update heard while the callkeep
    // reads are in flight is counted on top of what this handshake's log shows.
    _countUpdatesIn(stateHandshake);
    try {
      await _applyHandshake(stateHandshake);
    } finally {
      // Whatever became of the plan: the calls that lived through the
      // reconnect are owed their offer all the same.
      _renegotiateAfterReconnect(connection);
    }
  }

  Future<void> _applyHandshake(StateHandshake stateHandshake) async {
    add(
      _HandshakeSignalingEventState(registration: stateHandshake.registration, linesCount: stateHandshake.lines.length),
    );

    _assignInitialPresence(stateHandshake.presenceInfos);
    _assignInitialDialogs(stateHandshake.dialogInfos);

    // Hang up all active calls that are not associated with any line
    // or guest line, indicating that they are no longer valid.
    //
    // This is needed to drop or retain calls after reconnecting to the signaling server.
    // If you have troubles with line position mismatch replace the activeLineCallIds
    // computation with: https://gist.github.com/digiboridev/f7f1020731e8f247b5891983433bd159
    Set<String> activeLineCallIds = [
      ...stateHandshake.lines,
      stateHandshake.guestLine,
    ].whereType<Line>().map((line) => line.callId).toSet();
    _logger.info('_handleHandshakeReceived: activeLineCallIds=$activeLineCallIds');

    for (final activeCall in state.callsToTerminate(activeLineCallIds)) {
      _callPeerConnectionManager.conditionalCompleteError(activeCall.callId, 'Active call Request Terminated');
      add(
        _CallSignalingEvent.hangup(
          line: activeCall.line,
          callId: activeCall.callId,
          code: 487,
          reason: 'Request Terminated',
        ),
      );
    }

    // The callkeep reads are the only awaits on the way to the plan, and they
    // come first: the plan is then decided in the same turn it is executed,
    // from the state as it stands and from the session as the module knows
    // it now - a call that ended while the reads were in flight is already
    // gone from that handshake, whichever side ended it. What the bloc
    // processed meanwhile is the plan's input, not something it can overtake.
    final handshakeLines = [...stateHandshake.lines, stateHandshake.guestLine].whereType<Line>().toList();
    final lineCallIds = {
      for (final line in handshakeLines) ...[
        line.callId,
        ...line.callLogs.whereType<CallEventLog>().take(1).map((log) => log.callEvent.callId),
      ],
    };
    final connections = await callkeep.getConnections();
    final lineConnections = Map.fromIterables(lineCallIds, await Future.wait(lineCallIds.map(callkeep.getConnection)));
    final session = _callSignaling.sessionHandshake ?? stateHandshake;
    final actions = _handshakeProcessor.process(
      lines: session.lines,
      guestLine: session.guestLine,
      activeCalls: state.activeCalls,
      connections: connections,
      lineConnections: lineConnections,
      conference: session.conference,
      localConference: state.conference,
    );

    _logger.warning(
      '_handleHandshakeReceived: HandshakeProcessor actions=${actions.map((a) => a.runtimeType).toList()} '
      'activeCalls=${state.activeCalls.map((c) => '${c.callId}:${c.processingStatus}').toList()}',
    );

    for (final action in actions) {
      switch (action) {
        // The requests below go through the same lifecycle as an end the
        // user makes now - recorded until the server confirms them - and are
        // sent without waiting for their answers: an await between two
        // actions would reopen the window the plan was made to avoid, and
        // each action concerns one call. Where the processor found the
        // session being torn down it has already cut the plan short itself;
        // a hangup replayed from the termination queue says nothing about the
        // other lines, and stopping here once left a live call unanswered
        // while a queued decline kept failing.
        case HangupSignalingAction():
          unawaited(
            _dispatchTerminationRequest(
              request: QueuedTerminationRequest(
                type: QueuedTerminationRequestType.hangup,
                line: action.line,
                callId: action.callId,
              ),
              source: '_handleHandshakeReceived',
            ),
          );
          _logger.info('_handleHandshakeReceived: HangupSignalingAction sent, callId=${action.callId}');

        case DeclineSignalingAction():
          unawaited(
            _dispatchTerminationRequest(
              request: QueuedTerminationRequest(
                type: QueuedTerminationRequestType.decline,
                line: action.line,
                callId: action.callId,
                code: action.code,
              ),
              source: '_handleHandshakeReceived',
            ),
          );
          _logger.info('_handleHandshakeReceived: DeclineSignalingAction sent, callId=${action.callId}');

        case RestoreCallAction():
          add(action.toCallEvent());

        case HandleIncomingCallAction():
          // The caller's last word on the camera travels with the offer: a
          // media state dispatched after it would run before the mutation that
          // creates the call and find nothing to apply to.
          _logger.info('_handleHandshakeReceived: HandleIncomingCallAction, callId=${action.event.callId}');
          add(action.event.toCallEvent(offeredAt: action.offeredAt, remoteVideo: action.mediaState?.video));

        case DeliverOfferAction():
          // The handler is the same as for a live offer: it stores the offer
          // in the waiting call and reports the call to callkeep a second
          // time, which answers callIdAlreadyExists* and is handled there.
          // The state is read once more here - the queued signaling events
          // above may have already answered or removed the call.
          final waiting = state.retrieveActiveCall(action.event.callId);
          if (waiting != null && waiting.awaitsOffer) {
            _logger.info('_handleHandshakeReceived: delivering offer to push-registered call ${action.event.callId}');
            add(action.event.toCallEvent(offeredAt: null, remoteVideo: action.mediaState?.video));
          } else {
            _logger.info('_handleHandshakeReceived: offer for ${action.event.callId} no longer needed, skipping');
          }

        case DeliverUpdateAction():
          final attempt = _remoteUpdates.foundUnanswered(action.event, action.ordinal);
          if (attempt != null) _logger.warning('_handleHandshakeReceived: delivering the unanswered $attempt');
          _queueUpdate(action.event, attempt);

        case EndLocalCallAction():
          unawaited(callkeep.endCall(action.callId));

        case HangupStaleConferenceAction():
          // Never refused, a no-op without a room; the calls in it carry on.
          _logger.info('_handleHandshakeReceived: hanging up conference room ${action.room} this client does not hold');
          unawaited(
            _callSignaling
                .execute(ConferenceHangupRequest(transaction: WebtritSignalingClient.generateTransactionId()))
                ?.catchError(
                  (e, s) => callErrorReporter.handle(e, s, '_handleHandshakeReceived conferenceHangup error'),
                ),
          );

        case ForgetConferenceAction():
          // The room this client held is over, whatever ended it: the same
          // thing to do as for the server's own word that it is.
          _logger.info('_handleHandshakeReceived: the conference room ${state.conference.room} is gone');
          add(const _CallMutationEvent.conferenceTerminated());

        case AdoptConferenceAction():
          // The room stands; only the membership is the server's to state, as
          // an update states it. Whether the connection to its mixer stands
          // too is that connection's to say - see [RejoinConferenceAction].
          _logger.info('_handleHandshakeReceived: keeping conference room ${action.room}');
          add(_CallMutationEvent.conferenceUpdated(room: action.room, participants: action.participants));
          // Events of the room's video sent while the socket was down are
          // lost and it is not in the handshake (protocol section 18.7).
          _room.video.onRoomKept();

        case RejoinConferenceAction():
          _logger.info('_handleHandshakeReceived: still on the way back into conference room ${action.room}');
          add(const _CallMutationEvent.conferenceRejoin());
      }
    }
  }

  /// Renegotiates the calls that lived through a reconnect, once per
  /// connection, from its handshake (see
  /// [RenegotiationCoordinator.signalingConnected]). A call with a missed
  /// update handed over just now has it open, so its renegotiation waits
  /// for the answer ([RemoteUpdateNegotiation.putOffOffer]).
  void _renegotiateAfterReconnect(int connection) {
    for (final command in _renegotiationCoordinator.handshakeReceived(
      state.connectedCalls.map((call) => (callId: call.callId, lineId: call.line)),
      connection: connection,
    )) {
      _logger.warning('_renegotiateAfterReconnect: triggering safe renegotiation for call ${command.callId}');
      _executeRenegotiationCommand(command);
    }
  }

  Future<void> _onRestoreAcceptedCall(_RestoreAcceptedCall event, Emitter<CallState> emit) async {
    final CallkeepHandle handle;
    final String? callerDisplayName;
    final bool video;
    final JsepValue? incomingOffer;
    final CallDirection direction;

    if (event.incomingCallEvent != null) {
      final incoming = event.incomingCallEvent!;
      final jsep = JsepValue.fromOptional(incoming.jsep);
      handle = CallkeepHandle.number(incoming.caller);
      callerDisplayName = incoming.callerDisplayName;
      video = jsep?.hasVideo ?? false;
      incomingOffer = jsep;
      direction = CallDirection.incoming;
    } else {
      final callee = event.acceptedEvent.callee ?? '';
      final number = callee.replaceFirst(RegExp(r'^sips?:'), '').split('@').first;
      final jsep = JsepValue.fromOptional(event.acceptedEvent.jsep);
      handle = CallkeepHandle.number(number);
      callerDisplayName = null;
      video = jsep?.hasVideo ?? false;
      incomingOffer = null;
      direction = CallDirection.outgoing;
    }

    final contactName = (await contactResolver.resolve(handle.value))?.maybeName;
    final displayName = contactName ?? callerDisplayName;

    if (state.activeCalls.any((c) => c.callId == event.callId)) {
      _logger.warning('_onRestoreAcceptedCall: callId=${event.callId} already active, skipping');
      return;
    }

    final activeCall = ActiveCall(
      direction: direction,
      line: event.line,
      callId: event.callId,
      handle: handle,
      displayName: displayName,
      video: video,
      remoteCameraEnabled: event.remoteCameraEnabled,
      createdTime: clock.now(),
      incomingOffer: incomingOffer,
      processingStatus: direction == CallDirection.incoming
          ? CallProcessingStatus.incomingRestoringMedia
          : CallProcessingStatus.outgoingRestoringMedia,
    );
    emit(state.copyWithPushActiveCall(activeCall));

    add(
      _CallMutationEvent.restoreCall(
        callId: event.callId,
        line: event.line,
        acceptedTime: event.acceptedTime,
        incomingCallEvent: event.incomingCallEvent,
        acceptedEvent: event.acceptedEvent,
        held: event.held,
        pendingUpdate: event.pendingUpdate,
      ),
    );
  }

  // AppLifecycle

  void _onAppLifecycleState() {
    final state = _appLifecycle.state.value;
    _logger.finer('app lifecycle state: $state');
    // The state is null only while it is unknown (before the engine has a
    // view); once known it never changes back to null, so a null here
    // carries nothing to apply.
    if (state != null) add(_AppLifecycleStateChanged(state));
  }

  // CallkeepDelegate

  @override
  void continueStartCallIntent(CallkeepHandle handle, String? displayName, bool video) {
    _logger.fine(() => 'continueStartCallIntent handle: $handle displayName: $displayName video: $video');

    _continueStartCallIntent(handle, displayName, video);
  }

  Future<void> _continueStartCallIntent(CallkeepHandle handle, String? displayName, bool video) async {
    _logger.fine(
      () => StringBuffer()
        ..write('_continueStartCallIntent - Attempting to start call')
        ..write(' handle: $handle')
        ..write(' displayName: $displayName')
        ..write(' video: $video')
        ..write(' isHandshakeActive: ${state.isHandshakeEstablished}')
        ..write(' isSignalingActive: ${state.isSignalingEstablished}'),
    );

    try {
      // Wait until both signaling and handshake are active.
      // If the desired state is not reached within kSignalingClientConnectionTimeout, a TimeoutException will be thrown.
      final resolvedState = await stream
          .firstWhere((state) => state.isHandshakeEstablished && state.isSignalingEstablished)
          .timeout(kSignalingClientConnectionTimeout);

      if (isClosed) return;

      _logger.fine(
        () => StringBuffer()
          ..write('_continueStartCallIntent - Signaling and handshake are now active for')
          ..write(' handle: $handle')
          ..write(' displayName: $displayName')
          ..write(' video: $video')
          ..write(' isHandshakeActive: ${resolvedState.isHandshakeEstablished}')
          ..write(' isSignalingActive: ${resolvedState.isSignalingEstablished}'),
      );

      final event = CallControlEvent.started(
        generic: handle.isGeneric ? handle.value : null,
        number: handle.isNumber ? handle.value : null,
        email: handle.isEmail ? handle.value : null,
        displayName: displayName,
        video: video,
      );

      add(event);
    } on TimeoutException {
      if (isClosed) return;

      _logger.warning(
        () => StringBuffer()
          ..write('_continueStartCallIntent - Failed to start call')
          ..write(' handle: $handle')
          ..write(' (Signaling/handshake connection timed out after ${kSignalingClientConnectionTimeout.inSeconds}s)')
          ..write(' isHandshakeActive: ${state.isHandshakeEstablished}')
          ..write(' isSignalingActive: ${state.isSignalingEstablished}'),
      );

      submitNotification(const GeneralUnableToCallNotification());
    } catch (e, s) {
      if (isClosed) return;

      final severeMessage = StringBuffer()
        ..write('_continueStartCallIntent - An unexpected error occurred while waiting for signaling')
        ..write(' handle: $handle');
      _logger.severe(() => severeMessage, e, s);
      CrashlyticsUtils.recordError(e, stack: s, reason: severeMessage.toString());
    }
  }

  @override
  // The one way an incoming call the platform registered reaches the bloc, on
  // both platforms:
  // - iOS: CallKit registered the call of a VoIP push.
  // - Android: a call the push registered, handed over while this delegate is
  //   attached, and every still-ringing call replayed when the delegate attaches
  //   (after a push isolate or a restart).
  // The call usually is known from signaling as well; the bloc keeps one entry
  // per call id. Calls that ended on the phone while the app was away do not come
  // here: on Android the handshake plan reads them from callkeep's connections;
  // iOS exposes no connections, and such a call is known from signaling only.
  void didPresentIncomingCall(
    CallkeepHandle handle,
    String? displayName,
    bool video,
    String callId,
    CallkeepIncomingCallError? error,
  ) {
    _logger.fine(
      () =>
          'didPresentIncomingCall handle: $handle displayName: $displayName video: $video'
          ' callId: $callId error: $error',
    );

    add(_CallPushEventIncoming(callId: callId, handle: handle, displayName: displayName, video: video, error: error));
  }

  @override
  Future<bool> performStartCall(
    String callId,
    CallkeepHandle handle,
    String? displayNameOrContactIdentifier,
    bool video,
  ) {
    return _perform(
      _CallPerformEvent.started(callId, handle: handle, displayName: displayNameOrContactIdentifier, video: video),
    );
  }

  @override
  Future<bool> performAnswerCall(String callId) {
    return _perform(_CallPerformEvent.answered(callId));
  }

  @override
  Future<bool> performEndCall(String callId, CallkeepEndedBy endedBy) {
    return _perform(_CallPerformEvent.ended(callId, endedBy));
  }

  @override
  Future<bool> performSetHeld(String callId, bool onHold) {
    return _perform(_CallPerformEvent.setHeld(callId, onHold));
  }

  @override
  Future<bool> performSetMuted(String callId, bool muted) {
    return _perform(_CallPerformEvent.setMuted(callId, muted));
  }

  @override
  Future<bool> performSendDTMF(String callId, String key) {
    return _perform(_CallPerformEvent.sentDTMF(callId, key));
  }

  @override
  Future<bool> performSetCallGroup(String callId, String? groupWithCallId) {
    // Refused until the bloc keeps conference state. Accepting would let the OS
    // present a group the application does not know about, and every later
    // decision here - which calls to hold, which to hang up - reads that state.
    _logger.info('performSetCallGroup refused: callId=$callId groupWith=$groupWithCallId');
    return Future.value(false);
  }

  @override
  Future<bool> performAudioDeviceSet(String callId, CallkeepAudioDevice device) {
    final callDevice = CallAudioDevice.fromCallkeep(device);
    return _perform(_CallPerformEvent.audioDeviceSet(callId, callDevice));
  }

  @override
  Future<bool> performAudioDevicesUpdate(String callId, List<CallkeepAudioDevice> devices) {
    final callDevices = devices.map(CallAudioDevice.fromCallkeep).toList();
    return _perform(_CallPerformEvent.audioDevicesUpdate(callId, callDevices));
  }

  @override
  void didActivateAudioSession() {
    _mediaManager.didActivateAudioSession();
  }

  @override
  void didDeactivateAudioSession() {
    _mediaManager.didDeactivateAudioSession();
  }

  @override
  void didReset() {
    _logger.warning('didReset');
  }

  /// Places a call on behalf of [e.anchorCallId], tied to it.
  ///
  /// Whether the anchor can have one is asked again here: the person chose
  /// from the lists while the calls went on, and the call they started from
  /// may have ended or been merged since.
  Future<void> __onMutationControlLink(_CallMutationEventControlLink e, Emitter<CallState> emit) async {
    final allowed = state.canLinkCallTo(
      e.anchorCallId,
      purpose: e.purpose,
      isConferenceEnabled: capabilities.isConferenceEnabled,
    );
    if (!allowed) {
      _logger.warning('__onMutationControlLink: ${e.anchorCallId} cannot have a call placed for it now');
      submitNotification(const GeneralUnableToCallNotification());
      return;
    }

    // A leg stands for its room here (see [LinkedCall.intoRoom]).
    final intoRoom = state.isConferenced(e.anchorCallId);
    // Read before the call is placed: placing it holds the anchor, and only a
    // hold the link put on is the link's to take off. The room is not held.
    final anchorWasLive = !intoRoom && state.retrieveActiveCall(e.anchorCallId)?.held == false;

    // A participant added to a video conversation is called with video: to a
    // room that carries video, or for a video call that a room is to be made
    // of. A SIP participant called without video would never get the room's.
    final video =
        e.purpose == LinkedCallPurpose.join &&
        state.roomTakesVideo &&
        (intoRoom ? state.conference.hasVideo : state.retrieveActiveCall(e.anchorCallId)?.video == true);

    // Always from the main line: a call from another number is placed on the
    // guest line, which has no line number, and a transfer names a call by line.
    await _startOutgoing(
      emit,
      handle: e.handle,
      video: video,
      displayName: e.displayName,
      fromNumber: null,
      fromReplaces: null,
      source: '__onMutationControlLink',
      link: (callId) => LinkedCall(
        callId: callId,
        anchorCallId: e.anchorCallId,
        purpose: e.purpose,
        anchorWasLive: anchorWasLive,
        intoRoom: intoRoom,
      ),
    );
  }

  /// Brings the answered call into the conversation it was placed for:
  /// merged with the anchor call, or added to the room.
  ///
  /// Which of the two is read now, not from when the call was placed: the
  /// person may have merged the anchor into a room while the call rang, and a
  /// merge asked for a leg is refused. A room that stands apart from the
  /// anchor leaves the two calls apart, both on the screen; the server would
  /// refuse a second room.
  ///
  /// The link is over once this has run, joined or not. A refused merge
  /// leaves two ordinary calls - the new party answered and is talking, so
  /// ending their call would be worse - and the refusal has been said. The
  /// call ending while the server is asked is the exception: the link is left
  /// for [__onMutationLinkedCallFinish], queued by then, to give the anchor
  /// back.
  Future<void> __onMutationLinkedCallJoin(_CallMutationEventLinkedCallJoin e, Emitter<CallState> emit) async {
    var linked = state.linkedCall;
    if (linked == null || linked.callId != e.callId || linked.purpose != LinkedCallPurpose.join) return;
    final call = state.retrieveActiveCall(e.callId);
    if (call == null || !call.wasAccepted) return;

    if (!linked.intoRoom && state.isConferenced(linked.anchorCallId)) {
      linked = linked.copyWith(intoRoom: true);
      emit(state.copyWith(linkedCall: linked));
    }

    // A join that waits for a call being moved onto the conference codecs is
    // asked again as a join, so the link stays until it is made - or the
    // anchor would not be given back if the new call ended meanwhile.
    // Asked when the calls are on the conference codecs - perhaps after close(),
    // like any continuation of the room.
    void joinAgain() {
      if (!isClosed) add(_CallMutationEvent.linkedCallJoin(e.callId));
    }

    if (linked.intoRoom) {
      if (state.conference.phase != ConferencePhase.active) {
        // A room assembling or rejoining cannot take a call yet; the join is
        // made when it is up (see [_followLinkedCall]).
        emit(state.copyWith(linkedCall: linked.copyWith(awaitingRoom: true)));
        return;
      }
      if (!await _room.addCall(
        e.callId,
        _conferenceWrite(emit),
        source: '__onMutationLinkedCallJoin',
        request: joinAgain,
      )) {
        return;
      }
    } else if (state.conference.isPresent) {
      _logger.warning('__onMutationLinkedCallJoin: a room stands apart from ${linked.anchorCallId}; calls stay apart');
    } else {
      final done = await _room.merge(
        [linked.anchorCallId, e.callId],
        _conferenceWrite(emit),
        source: '__onMutationLinkedCallJoin',
        request: joinAgain,
      );
      if (!done) return;
    }

    if (state.retrieveActiveCall(e.callId) == null) return;
    if (state.linkedCall?.callId == e.callId) emit(state.copyWith(linkedCall: null));
  }

  /// Gives the anchor back after the linked call is gone without having done
  /// what it was placed for.
  ///
  /// Runs only once the call has left [CallState.activeCalls], so the anchor
  /// is taken off hold strictly after the linked call ended: two calls off
  /// hold at once are not allowed by the operating system - iOS drops one of
  /// them, Android holds the older one again.
  Future<void> __onMutationLinkedCallFinish(_CallMutationEventLinkedCallFinish e, Emitter<CallState> emit) async {
    final linked = state.linkedCall;
    if (linked == null || linked.callId != e.callId) return;
    if (state.retrieveActiveCall(e.callId) != null) return;

    emit(state.copyWith(linkedCall: null));
    final failure = linked.failure ?? LinkedCallFailure.failed;
    _logger.info('__onMutationLinkedCallFinish: linked call ${e.callId} ended ($failure)');

    // A room is not held for the call (see [LinkedCall.intoRoom]): it comes
    // back by itself once no call outside it is up.
    if (linked.anchorWasLive && !linked.intoRoom) {
      final anchor = state.retrieveActiveCall(linked.anchorCallId);
      // A call answered while the linked one rang is the live one now; taking
      // the anchor off hold beside it would be the two live calls the
      // operating system does not allow. The anchor stays held, to be resumed
      // by hand as any held call is.
      final anotherIsLive = state.activeCalls.any(
        (call) => call.callId != linked.anchorCallId && call.wasAccepted && !call.held && !call.wasHungUp,
      );
      if (anchor != null && !anchor.wasHungUp && !state.isConferenced(linked.anchorCallId) && !anotherIsLive) {
        await callkeep.setHeld(linked.anchorCallId, onHold: false);
      }
    }

    // Busy and every other refusal are already told by the hangup itself; a
    // decline and an unanswered call are not, since for an ordinary call the
    // person who placed it sees the call end and knows why.
    if (failure == LinkedCallFailure.declined || failure == LinkedCallFailure.unanswered) {
      submitNotification(LinkedCallFailedNotification(failure));
    }
  }

  /// The anchor is gone while the linked call is still up. The person placed
  /// that call themselves, so it stays as an ordinary call; only the tie to a
  /// call that no longer exists goes.
  Future<void> __onMutationLinkedCallDetach(_CallMutationEventLinkedCallDetach e, Emitter<CallState> emit) async {
    if (state.linkedCall?.callId != e.callId) return;
    _logger.info('__onMutationLinkedCallDetach: the anchor of linked call ${e.callId} is gone');
    emit(state.copyWith(linkedCall: null));
  }

  /// Notes why the linked call [callId] is ending, the first time a reason is
  /// known; a later, vaguer one - the server confirming a hangup the person
  /// asked for - does not replace it.
  void _recordLinkedCallFailure(String callId, LinkedCallFailure failure, Emitter<CallState> emit) {
    final linked = state.linkedCall;
    if (linked == null || linked.callId != callId || linked.failure != null) return;
    emit(state.copyWith(linkedCall: linked.copyWith(failure: failure)));
  }

  /// Applies [wanted] to [callId]'s own connection, and says whether there was
  /// a call to apply it to.
  ///
  /// The order is the rule rather than a detail. The microphone is given up
  /// before anything else and taken back after everything else, so a change
  /// that fails halfway leaves the call quieter and never louder - what is
  /// private closes first. What is heard goes the other way: it is restored
  /// before the sender is touched at all, so a slow or failing sender - even
  /// one that only has to confirm a microphone that is already off - never
  /// leaves the user deaf to a call he has back.
  Future<bool> _applyCallAudio(String callId, CallAudio wanted) async {
    final call = state.retrieveActiveCall(callId);
    if (call == null) return false;
    // Nothing is woken on a call that is on its way out. Silencing one stays
    // allowed: it can only make it quieter.
    final wakes = wanted.microphone || wanted.audible;
    if (wakes && (call.wasHungUp || call.processingStatus == CallProcessingStatus.disconnecting)) return false;
    if (wanted.audible) _setInboundAudioEnabled(call, true);
    if (!wanted.microphone) await _setMicrophoneAttached(callId, attached: false);
    if (!wanted.audible) _setInboundAudioEnabled(call, false);
    if (wanted.microphone) await _setMicrophoneAttached(callId, attached: true);
    return true;
  }

  void _setInboundAudioEnabled(ActiveCall call, bool enabled) {
    for (final track in call.remoteStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = enabled;
    }
  }

  /// Puts the microphone on [callId]'s own connection, or takes it off.
  ///
  /// Mute is a property of one connection, not of the microphone: the app
  /// captures one pooled track and hands the same one to every call and to
  /// the conference room, so disabling that track would silence all of them
  /// at once. Detaching it from a sender stops only what that connection
  /// sends.
  Future<void> _setMicrophoneAttached(String callId, {required bool attached}) async {
    try {
      final peerConnection = await _callPeerConnectionManager.retrieve(callId, allowWaiting: false);
      if (peerConnection == null) return;
      final sender = await peerConnection.audioSender();
      if (sender == null) {
        _logger.warning('_setMicrophoneAttached: $callId has no audio sender, the microphone is unchanged');
        return;
      }
      if (!attached) {
        await sender.detachMicrophone();
        _logger.info('_setMicrophoneAttached: $callId detached');
        return;
      }
      final audioTrack = state.retrieveActiveCall(callId)?.localStream?.getAudioTracks().firstOrNull;
      if (audioTrack != null) await sender.attachMicrophone(audioTrack);
      _logger.info('_setMicrophoneAttached: $callId attached (track=${audioTrack?.id})');
    } catch (e, stackTrace) {
      callErrorReporter.handle(e, stackTrace, '_setMicrophoneAttached error');
    }
  }

  // helpers

  /// Hands a request of the platform to its handler and returns the answer.
  ///
  /// Past the bloc's own [add], which would drop the request of a closed bloc
  /// and leave the platform waiting for an answer that never comes: a closed
  /// bloc throws here, and the platform has its answer in the error.
  Future<bool> _perform(_CallPerformEvent callPerformEvent) {
    super.add(callPerformEvent);
    return callPerformEvent.future;
  }

  Future<RTCPeerConnection> _createPeerConnection(String callId, int? lineId) {
    return _callPeerConnectionManager.createPeerConnection(
      callId,
      observer: PeerConnectionObserver(
        onSignalingState: (state) => add(_PeerConnectionEvent.signalingStateChanged(callId, state)),
        onConnectionState: (state) => add(_PeerConnectionEvent.connectionStateChanged(callId, state)),
        onIceGatheringState: (state) => add(_PeerConnectionEvent.iceGatheringStateChanged(callId, state)),
        onIceConnectionState: (state) => add(_PeerConnectionEvent.iceConnectionStateChanged(callId, state)),
        onIceCandidate: (candidate) => add(_PeerConnectionEvent.iceCandidateIdentified(callId, candidate)),
        onAddStream: (stream) => add(_PeerConnectionEvent.streamAdded(callId, stream)),
        onRemoveStream: (stream) => add(_PeerConnectionEvent.streamRemoved(callId, stream)),
        // onAddTrack fires during renegotiation when a new track is added to an
        // existing stream. In that case onAddStream does NOT re-fire (only fired
        // once per unique stream ID). Forwarding the stream here ensures the BLoC
        // state is updated with the latest stream reference when video is added
        // mid-call (e.g. after a glare-resolution rollback).
        onAddTrack: (stream, track) => add(_PeerConnectionEvent.streamAdded(callId, stream)),
        onTrack: (event) {
          // Typically fired on upgrade to video, without firing onAddStream.
          // The event may contain multiple streams but in practice we only handle the first one since our use case is limited to a single audio/video stream per call.
          final stream = event.streams.isNotEmpty ? event.streams.first : null;
          if (stream != null) {
            add(_PeerConnectionEvent.streamAdded(callId, stream));
          } else {
            _logger.warning('PeerConnectionObserver.onTrack fired with empty streams for callId=$callId');
          }
        },
        onRenegotiationNeeded: (pc) {
          // Skips initial triggering that happens during peer connection setup
          if (pc.signalingState != null) add(_PeerConnectionEvent.renegotiationNeeded(callId, lineId));
        },
      ),
    );
  }

  /// Attempts to execute a termination request immediately.
  /// If it fails due to connectivity issues, the request is queued for later retry.
  ///
  /// The [source] parameter is used for logging to indicate where the request originated.
  Future<void> _dispatchTerminationRequest({required QueuedTerminationRequest request, required String source}) async {
    /// Put upfront in the repository to ensure it's recorded even if the app is killed before the async operation completes.
    final queued = _putTerminationRequest(request);
    try {
      await _executeTerminationRequest(queued);
      // Acknowledged, not yet done: the entry stays until the server's hangup
      // for the call confirms it, so a handshake planned in between still
      // sees the call as one being ended rather than as one to bring back.
    } on SignalingErrorException catch (e, s) {
      // The server received the request and refused it - the call is gone
      // already, or the request is not applicable to it. Sending the same
      // request again on the next handshake would get the same answer, and a
      // queued entry would only end up in that handshake's plan.
      queuedTerminationRequestsRepository.remove(request);
      _logger.warning('_dispatchTerminationRequest refused by the server, not retried. source=$source', e, s);
    } catch (e, s) {
      // The request did not reach the server (socket down, timeout): it is
      // replayed from the repository by the next handshake.
      _logger.warning('_dispatchTerminationRequest failed, request queued for retry. source=$source', e, s);
    }
  }

  /// Puts [request] in the queue and returns what was queued. A decline already queued as the
  /// user's keeps that mark when the same decline is put again by a path that ends the call on
  /// the app's behalf (a handshake replay, a second end of the same call): who declined first
  /// is what the server's answer to the decline is reported as.
  QueuedTerminationRequest _putTerminationRequest(QueuedTerminationRequest request) {
    final queued = queuedTerminationRequestsRepository.getAll[request.key];
    // A later put of the same decline (a ring timeout, the handshake's replay)
    // names no code of its own and may not come from the user: the code the
    // call was first refused with and a decline the user made stay.
    final put = queued == null
        ? request
        : request.copyWith(
            declinedByUser: request.declinedByUser || queued.declinedByUser,
            code: request.code ?? queued.code,
          );
    queuedTerminationRequestsRepository.put(put);
    return put;
  }

  Future<void> _executeTerminationRequest(QueuedTerminationRequest request) async {
    switch (request.type) {
      case QueuedTerminationRequestType.hangup:
        await _callSignaling.execute(
          HangupRequest(
            transaction: WebtritSignalingClient.generateTransactionId(),
            line: request.line,
            callId: request.callId,
          ),
        );
      case QueuedTerminationRequestType.decline:
        await _callSignaling.execute(
          DeclineRequest(
            transaction: WebtritSignalingClient.generateTransactionId(),
            line: request.line,
            callId: request.callId,
            code: request.code,
          ),
        );
    }
  }

  void _addToRecents(ActiveCall activeCall) {
    final number = activeCall.handle.value;
    final username = activeCall.displayName;

    _logger.info(
      '[Recents:store] '
      'direction=${activeCall.direction.name} '
      'number.hash=${number.hashCode} '
      'username.hash=${username?.hashCode} '
      'numberEqualsUsername=${number == username} '
      'usernameIsNull=${username == null}',
    );

    NewCall call = (
      direction: activeCall.direction,
      number: number,
      video: activeCall.video,
      username: username,
      createdTime: activeCall.createdTime,
      acceptedTime: activeCall.acceptedTime,
      hungUpTime: activeCall.hungUpTime,
    );
    callLogsRepository.add(call);
  }

  Future<void> _releaseLocalStream(MediaStream? stream) async {
    if (stream == null) return;
    await userMediaBuilder.release(stream);
  }

  Future<void> _assignInitialPresence(List<SignalingPresenceInfo> data) async {
    _logger.info('Received initial presence info: ${data.length} entries');

    final presenceInfo = data.map(SignalingPresenceInfoMapper.fromSignaling).toList();
    presenceInfoRepository.setInitialPresenceInfo(presenceInfo);
  }

  Future<void> _assignNumberPresence(String number, List<SignalingPresenceInfo> data) async {
    _logger.info('Received presence update for number $number: ${data.length} entries');

    final presenceInfo = data.map(SignalingPresenceInfoMapper.fromSignaling).toList();
    presenceInfoRepository.setNumberPresence(number, presenceInfo);
  }

  Future<void> _assignInitialDialogs(List<SignalingDialogInfo> data) async {
    _logger.info('Received initial dialogs: ${data.length} dialogs');

    final dialogInfos = data.map(SignalingDialogInfoMapper.fromSignaling).toList();
    dialogInfoRepository.setInitialDialogInfo(dialogInfos);
  }

  Future<void> _assignNumberDialogs(String number, List<SignalingDialogInfo> data) async {
    _logger.info('Received dialogs update for number $number: ${data.length} dialogs');

    final dialogInfos = data.map(SignalingDialogInfoMapper.fromSignaling).toList();
    dialogInfoRepository.setNumberDialogs(number, dialogInfos);
  }

  Future<void> syncPresenceSettings() async {
    final now = DateTime.now();
    final lastSync = presenceSettingsRepository.lastSettingsSync;
    final presenceSettings = presenceSettingsRepository.presenceSettings;

    final canUpdate = state.callServiceState.status == CallStatus.ready;
    bool shouldUpdate = false;
    if (lastSync == null) {
      shouldUpdate = true;
    } else if (presenceSettings.timestamp.difference(lastSync).inSeconds > 0) {
      shouldUpdate = true;
    } else if (now.difference(lastSync).inMinutes >= 30) {
      shouldUpdate = true;
    }

    if (shouldUpdate && canUpdate) {
      _logger.fine('_presenceInfoSyncTimer: updating presence settings');
      try {
        await _callSignaling.execute(
          PresenceSettingsUpdateRequest(
            transaction: clock.now().millisecondsSinceEpoch.toString(),
            settings: SignalingPresenceSettingsMapper.toSignaling(presenceSettings),
          ),
        );
        presenceSettingsRepository.updateLastSettingsSync(now);
        _logger.fine('Presence settings updated at $now');
      } on Exception catch (e, s) {
        _logger.warning('Failed to update presence settings', e, s);
      }
    }
  }

  void _checkSenderResult(RTCRtpSender? senderResult, String kind) {
    if (senderResult == null) {
      _logger.warning('safeAddTrack for $kind returned null: track not added, possibly due to closed connection');
    }
  }

  /// Schedules an ICE restart for [callId] after a short delay to allow a newly created
  /// network interface (e.g. VPN tunnel) to finish initializing before ICE probing starts.
  /// Any pending restart for the same call is cancelled and rescheduled on each call, so
  /// rapid consecutive connectivity events result in a single restart.
  void _scheduleIceRestart(String callId) {
    if (isClosed) return;
    _renegotiationCoordinator.networkAvailable(callId);
  }

  void _executeRenegotiationCommand(RenegotiationCommand command) {
    if (isClosed) return;
    switch (command) {
      case RestartIce(:final callId):
        add(_IceRestartTriggered(callId));
      case Renegotiate(:final callId, :final lineId):
        add(_CallMutationEvent.renegotiate(callId, lineId));
      case ResumePulledCall(:final callId, :final attempt):
        add(_CallMutationEvent.resumeAfterPull(callId, attempt));
    }
  }

  /// The pulled call's resume offer and its outcome; see [PulledCallResumer].
  late final PulledCallResumer _pulledCallResumer;

  PulledCallView? _pulledCallView(String callId) {
    final call = state.retrieveActiveCall(callId);
    if (call == null) return null;
    return (
      signalingReady: _callSignaling.isConnected && state.isSignalingEstablished,
      pulled: call.fromReplaces != null,
      connected: call.processingStatus == CallProcessingStatus.connected,
      hungUp: call.wasHungUp,
      held: call.held,
      conferenced: state.isConferenced(callId) || _room.legNegotiation.moves(callId),
      updating: call.updating,
      line: call.line == _kUndefinedLine ? null : call.line,
      video: call.video,
    );
  }

  void _prepareResumeOffer(String callId, RTCSessionDescription offer) {
    sdpMunger?.apply(offer);
    _keepConferenceCodecs(callId, offer);
  }

  Future<void> __onMutationResumeAfterPull(_CallMutationEventResumeAfterPull e, Emitter<CallState> emit) {
    return _pulledCallResumer.run(
      e.callId,
      e.attempt,
      setUpdating: (updating) =>
          emit(state.copyWithMappedActiveCall(e.callId, (call) => call.copyWith(updating: updating))),
    );
  }

  void _removeActiveCall(String callId, Emitter<CallState> emit) {
    _renegotiationCoordinator.callRemoved(callId);
    _room.legNegotiation.callRemoved(callId);
    _offerHolds.callRemoved(callId);
    _remoteUpdates.forget(callId);
    emit(state.copyWithPopActiveCall(callId));
  }

  Future<void> _onIceRestartTriggered(_IceRestartTriggered event, Emitter<CallState> emit) async {
    add(_CallMutationEvent.restartIce(event.callId));
  }

  Never _onGetUserMediaPushKitTimeout() {
    _logger.warning(
      'getUserMedia blocked for ${_getUserMediaPushKitTimeout.inSeconds}s — aborting to stay within PushKit deadline',
    );
    throw TimeoutException('getUserMedia timeout', _getUserMediaPushKitTimeout);
  }
}

/// The calls as the conference room reads them: the bloc's state, and the
/// audio of one call.
class _BlocConferenceCalls implements ConferenceCalls {
  _BlocConferenceCalls(this._bloc);

  final CallBloc _bloc;

  @override
  ConferenceState get conference => _bloc.state.conference;

  @override
  ActiveCall? call(String callId) => _bloc.state.retrieveActiveCall(callId);

  @override
  String? get focusedCallId => _bloc.state.focusedCall?.callId;

  @override
  bool get canMerge => _bloc.state.canMerge(isConferenceEnabled: _bloc.capabilities.isConferenceEnabled);

  @override
  Map<String, int> mergeableLegs(Iterable<String> callIds) => _bloc.state.mergeableLegs(callIds);

  @override
  ConferenceMembershipPlan membershipFrom(List<ConferenceParticipant> participants) =>
      _bloc.state.membershipFrom(participants);

  @override
  bool get hostIsOnAnotherCall => _bloc.state.liveCallsOutsideRoom.isNotEmpty;

  @override
  Future<bool> restoreAudio(String callId) => _bloc._restoreCallAudio(callId);

  @override
  Future<bool> applyAudio(String callId, CallAudio wanted) => _bloc._applyCallAudio(callId, wanted);

  @override
  Future<String?> audioCodecInUse(String callId) => _bloc._audioCodecInUse(callId);

  @override
  Iterable<ActiveCall> get all => _bloc.state.activeCalls;
}
