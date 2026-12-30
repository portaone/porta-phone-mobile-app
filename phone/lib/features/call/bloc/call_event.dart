part of 'call_bloc.dart';

sealed class CallEvent extends Equatable {
  const CallEvent();

  @override
  List<Object?> get props => [];
}

class CallStarted extends CallEvent {
  const CallStarted();
}

class _AppLifecycleStateChanged extends CallEvent {
  const _AppLifecycleStateChanged(this.state);

  final AppLifecycleState state;

  @override
  List<Object?> get props => [state];
}

class _ConnectivityResultChanged extends CallEvent {
  const _ConnectivityResultChanged(this.result);

  final ConnectivityResult result;

  @override
  List<Object?> get props => [result];
}

class _VoiceNoiseReductionFailedChanged extends CallEvent {
  const _VoiceNoiseReductionFailedChanged(this.failed);

  final bool failed;

  @override
  List<Object?> get props => [failed];
}

/// The screen share changed; the state reads it again (`ScreenShareCoordinator.state`).
class _ScreenShareChanged extends CallEvent {
  const _ScreenShareChanged();
}

class _NavigatorMediaDevicesChanged extends CallEvent {
  const _NavigatorMediaDevicesChanged();
}

class _PullSettled extends CallEvent {
  const _PullSettled(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _IceRestartTriggered extends CallEvent {
  const _IceRestartTriggered(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

// registration event change

class _RegistrationChanged extends CallEvent {
  const _RegistrationChanged({required this.registration});

  final Registration registration;

  @override
  List<Object?> get props => [registration];
}

// handle app state

sealed class _ResetStateEvent extends CallEvent {
  const _ResetStateEvent();

  const factory _ResetStateEvent.completeCalls() = _ResetStateEventCompleteCalls;

  const factory _ResetStateEvent.completeCall(String callId, {CallkeepEndCallReason endReason}) =
      _ResetStateEventCompleteCall;
}

class _ResetStateEventCompleteCalls extends _ResetStateEvent {
  const _ResetStateEventCompleteCalls();
}

class _ResetStateEventCompleteCall extends _ResetStateEvent {
  const _ResetStateEventCompleteCall(this.callId, {this.endReason = CallkeepEndCallReason.remoteEnded});

  final String callId;
  final CallkeepEndCallReason endReason;

  @override
  List<Object?> get props => [callId, endReason];
}

// signaling client events

sealed class _SignalingClientEvent extends CallEvent {
  const _SignalingClientEvent();

  const factory _SignalingClientEvent.connecting() = _SignalingClientEventConnecting;

  const factory _SignalingClientEvent.connected() = _SignalingClientEventConnected;

  const factory _SignalingClientEvent.failed(Object error) = _SignalingClientEventFailed;

  const factory _SignalingClientEvent.disconnecting() = _SignalingClientEventDisconnecting;

  const factory _SignalingClientEvent.disconnected(int? code, String? reason) = _SignalingClientEventDisconnected;
}

class _SignalingClientEventConnecting extends _SignalingClientEvent {
  const _SignalingClientEventConnecting();
}

class _SignalingClientEventConnected extends _SignalingClientEvent {
  const _SignalingClientEventConnected();
}

class _SignalingClientEventFailed extends _SignalingClientEvent {
  const _SignalingClientEventFailed(this.error);

  final Object error;

  @override
  List<Object?> get props => [error];
}

class _SignalingClientEventDisconnecting extends _SignalingClientEvent {
  const _SignalingClientEventDisconnecting();
}

class _SignalingClientEventDisconnected extends _SignalingClientEvent {
  const _SignalingClientEventDisconnected(this.code, this.reason);

  final int? code;

  final String? reason;

  @override
  List<Object?> get props => [code, reason];
}

// handshake signaling events

class _HandshakeSignalingEventState extends CallEvent {
  const _HandshakeSignalingEventState({
    required this.registration,
    required this.linesCount,
    this.conferenceWithoutVideo = const ConferenceWithoutVideo(),
  });

  final Registration registration;

  final int linesCount;

  /// The calls the handshake's lines say are in a conference without video: the whole set.
  final ConferenceWithoutVideo conferenceWithoutVideo;

  @override
  List<Object?> get props => [registration, linesCount, conferenceWithoutVideo];
}

// call signaling events

sealed class _CallSignalingEvent extends CallEvent {
  const _CallSignalingEvent();

  const factory _CallSignalingEvent.incoming({
    required int? line,
    required String callId,
    required String callee,
    required String caller,
    String? callerDisplayName,
    String? referredBy,
    String? replaceCallId,
    bool? isFocus,
    JsepValue? jsep,
    bool? remoteVideo,
    required DateTime? offeredAt,
    required int? offerId,
  }) = _CallSignalingEventIncoming;

  const factory _CallSignalingEvent.ringing({required int? line, required String callId}) = _CallSignalingEventRinging;

  const factory _CallSignalingEvent.proceeding({required int? line, required String callId, required int code}) =
      _CallSignalingEventProceeding;

  const factory _CallSignalingEvent.progress({
    required int? line,
    required String callId,
    required String callee,
    JsepValue? jsep,
  }) = _CallSignalingEventProgress;

  const factory _CallSignalingEvent.accepted({
    required int? line,
    required String callId,
    String? callee,
    JsepValue? jsep,
  }) = _CallSignalingEventAccepted;

  const factory _CallSignalingEvent.hangup({
    required int? line,
    required String callId,
    required int code,
    required String reason,
    String? cause,
    bool serviceUnreachable,
  }) = _CallSignalingEventHangup;

  const factory _CallSignalingEvent.callUpdating({
    required int? line,
    required String callId,
    required String callee,
    required String caller,
    required CallUpdateAttempt attempt,
    String? callerDisplayName,
    String? referredBy,
    String? replaceCallId,
    bool? isFocus,
    JsepValue? jsep,
  }) = _CallSignalingEventCallUpdating;

  const factory _CallSignalingEvent.peerMediaState({required int? line, required String callId, required bool video}) =
      _CallSignalingEventPeerMediaState;

  /// What the other party of this call says about a room-wide mute of it.
  const factory _CallSignalingEvent.peerConferenceMute({
    required int? line,
    required String callId,
    required bool muted,
  }) = _CallSignalingEventPeerConferenceMute;

  /// What the other party of this call says about having stepped aside from the
  /// room they host.
  const factory _CallSignalingEvent.peerConferenceHostAway({
    required int? line,
    required String callId,
    required bool away,
  }) = _CallSignalingEventPeerConferenceHostAway;

  /// The far end put the call [callId] into the conference [room] that has no video
  /// ([joined]), or it left it.
  const factory _CallSignalingEvent.conferenceWithoutVideo({
    required String callId,
    required int room,
    required bool joined,
  }) = _CallSignalingEventConferenceWithoutVideo;

  const factory _CallSignalingEvent.updating({required int? line, required String callId}) =
      _CallSignalingEventUpdating;

  const factory _CallSignalingEvent.updated({required int? line, required String callId}) = _CallSignalingEventUpdated;

  /// The far end refused an offer of ours that the server had already
  /// acknowledged with `updating`: no answer is coming for it.
  const factory _CallSignalingEvent.declining({required int? line, required String callId, required int code}) =
      _CallSignalingEventDeclining;

  const factory _CallSignalingEvent.transfer({
    required int? line,
    required String referId,
    required String referTo,
    required String? referredBy,
    required String? replaceCallId,
  }) = _CallSignalingEventTransfer;

  const factory _CallSignalingEvent.transferring({required int? line, required String callId}) =
      _CallSignalingEventTransferring;

  const factory _CallSignalingEvent.transferAccepted({required int? line, required String callId}) =
      _CallSignalingEventTransferAccepted;

  const factory _CallSignalingEvent.transferFailed({required int? line, required String callId, int? code}) =
      _CallSignalingEventTransferFailed;

  const factory _CallSignalingEvent.notifyRefer({
    required int? line,
    required String callId,
    required String? notify,
    required SubscriptionState? subscriptionState,
    required ReferNotifyState state,
  }) = _CallSignalingEventNotifyRefer;

  const factory _CallSignalingEvent.notifyUnknown({
    required int? line,
    required String callId,
    required String? notify,
    required SubscriptionState? subscriptionState,
    required String? contentType,
    required String? content,
  }) = _CallSignalingEventNotifyUnknown;

  const factory _CallSignalingEvent.registration(
    RegistrationStatus status, {
    int? code,
    String? reason,
    bool serviceUnreachable,
  }) = _CallSignalingEventRegistration;

  const factory _CallSignalingEvent.callError({
    required int? line,
    required String callId,
    required int code,
    required String reason,
  }) = _CallSignalingEventCallError;
}

sealed class _GlobalEvent extends CallEvent {
  const _GlobalEvent();

  @override
  List<Object?> get props => [];

  const factory _GlobalEvent.numberPresenceUpdate({
    required String number,
    required List<SignalingPresenceInfo> presenceInfo,
  }) = _GlobalEventNumberPresenceUpdate;

  const factory _GlobalEvent.numberDialogsUpdate({
    required String number,
    required List<SignalingDialogInfo> dialogInfos,
  }) = _GlobalEventNumberDialogsUpdate;
}

class _CallSignalingEventIncoming extends _CallSignalingEvent {
  const _CallSignalingEventIncoming({
    required this.line,
    required this.callId,
    required this.callee,
    required this.caller,
    this.callerDisplayName,
    this.referredBy,
    this.replaceCallId,
    this.isFocus,
    this.jsep,
    this.remoteVideo,
    required this.offeredAt,
    required this.offerId,
  });

  final int? line;

  final String callId;

  final String callee;

  final String caller;

  final String? callerDisplayName;

  final String? referredBy;

  final String? replaceCallId;

  final bool? isFocus;

  final JsepValue? jsep;

  /// The caller's camera as last reported before this call was seen here, when
  /// the call is restored from a log rather than heard live; null otherwise.
  final bool? remoteVideo;

  /// When the server offered the call: the moment the signaling socket delivered it, or for a call
  /// a handshake lists among the server's lines the server's time of its offer in the line's log -
  /// a replay of a call the app already ended keeps the time of that call. Null when the offer
  /// carries no time (an offer handed to a call the app already holds).
  final DateTime? offeredAt;

  /// The server's identity of the offer ([IncomingCallEvent.offeredAt]), the same for the live
  /// event, the push of the offer and the offer a handshake lists: the platform refuses a push
  /// that names an offer the app already reported as ended. Null when the server sent none, and
  /// for an offer handed to a call the app already holds.
  final int? offerId;

  @override
  List<Object?> get props => [
    line,
    callId,
    callee,
    caller,
    callerDisplayName,
    referredBy,
    replaceCallId,
    isFocus,
    jsep,
    offeredAt,
    offerId,
  ];
}

class _CallSignalingEventRinging extends _CallSignalingEvent {
  const _CallSignalingEventRinging({required this.line, required this.callId});

  final int? line;

  final String callId;

  @override
  List<Object?> get props => [line, callId];
}

class _CallSignalingEventProceeding extends _CallSignalingEvent {
  const _CallSignalingEventProceeding({required this.line, required this.callId, required this.code});

  final int? line;

  final String callId;

  /// SIP code of the provisional answer: 180 - plain alerting, no media will
  /// follow for now; 183 - the switch is still working, early media may follow.
  final int code;

  @override
  List<Object?> get props => [line, callId, code];
}

class _CallSignalingEventProgress extends _CallSignalingEvent {
  const _CallSignalingEventProgress({required this.line, required this.callId, required this.callee, this.jsep});

  final int? line;

  final String callId;

  final String callee;

  final JsepValue? jsep;

  @override
  List<Object?> get props => [line, callId, callee, jsep];
}

class _CallSignalingEventAccepted extends _CallSignalingEvent {
  const _CallSignalingEventAccepted({required this.line, required this.callId, this.callee, this.jsep});

  final int? line;

  final String callId;

  final String? callee;

  final JsepValue? jsep;

  @override
  List<Object?> get props => [line, callId, callee, jsep];
}

class _CallSignalingEventHangup extends _CallSignalingEvent {
  const _CallSignalingEventHangup({
    required this.line,
    required this.callId,
    required this.code,
    required this.reason,
    this.cause,
    this.serviceUnreachable = false,
  });

  final int? line;
  final String callId;
  final int code;
  final String reason;
  final bool serviceUnreachable;

  /// The server's name for why it refused the call, as the hangup carried it; null when none.
  final String? cause;

  @override
  List<Object?> get props => [line, callId, code, reason, cause, serviceUnreachable];
}

class _CallSignalingEventPeerMediaState extends _CallSignalingEvent {
  const _CallSignalingEventPeerMediaState({required this.line, required this.callId, required this.video});

  final int? line;

  final String callId;

  final bool video;

  @override
  List<Object?> get props => [line, callId, video];
}

class _CallSignalingEventPeerConferenceMute extends _CallSignalingEvent {
  const _CallSignalingEventPeerConferenceMute({required this.line, required this.callId, required this.muted});
  final int? line;
  final String callId;
  final bool muted;
  @override
  List<Object?> get props => [line, callId, muted];
}

class _CallSignalingEventPeerConferenceHostAway extends _CallSignalingEvent {
  const _CallSignalingEventPeerConferenceHostAway({required this.line, required this.callId, required this.away});
  final int? line;
  final String callId;
  final bool away;
  @override
  List<Object?> get props => [line, callId, away];
}

class _CallSignalingEventConferenceWithoutVideo extends _CallSignalingEvent {
  const _CallSignalingEventConferenceWithoutVideo({required this.callId, required this.room, required this.joined});
  final String callId;
  final int room;
  final bool joined;
  @override
  List<Object?> get props => [callId, room, joined];
}

class _CallSignalingEventCallUpdating extends _CallSignalingEvent {
  const _CallSignalingEventCallUpdating({
    required this.line,
    required this.callId,
    required this.callee,
    required this.caller,
    required this.attempt,
    this.callerDisplayName,
    this.referredBy,
    this.replaceCallId,
    this.isFocus,
    this.jsep,
  });

  final int? line;

  final String callId;

  final String callee;

  final String caller;

  final String? callerDisplayName;

  final String? referredBy;

  final String? replaceCallId;

  final bool? isFocus;

  final JsepValue? jsep;

  /// The attempt to handle this update, which the handler reports on.
  final CallUpdateAttempt attempt;

  @override
  List<Object?> get props => [
    line,
    callId,
    callee,
    caller,
    callerDisplayName,
    referredBy,
    replaceCallId,
    isFocus,
    jsep,
    attempt,
  ];
}

class _CallSignalingEventUpdating extends _CallSignalingEvent {
  const _CallSignalingEventUpdating({required this.line, required this.callId});

  final int? line;

  final String callId;

  @override
  List<Object?> get props => [line, callId];
}

class _CallSignalingEventUpdated extends _CallSignalingEvent {
  const _CallSignalingEventUpdated({required this.line, required this.callId});

  final int? line;

  final String callId;

  @override
  List<Object?> get props => [line, callId];
}

class _CallSignalingEventDeclining extends _CallSignalingEvent {
  const _CallSignalingEventDeclining({required this.line, required this.callId, required this.code});

  final int? line;

  final String callId;

  final int code;

  @override
  List<Object?> get props => [line, callId, code];
}

class _CallSignalingEventTransfer extends _CallSignalingEvent {
  const _CallSignalingEventTransfer({
    required this.line,
    required this.referId,
    required this.referTo,
    required this.referredBy,
    required this.replaceCallId,
  });

  final int? line;

  final String referId;

  final String referTo;

  final String? referredBy;

  final String? replaceCallId;

  @override
  List<Object?> get props => [line, referId, referTo, referredBy, replaceCallId];
}

class _CallSignalingEventTransferring extends _CallSignalingEvent {
  const _CallSignalingEventTransferring({required this.line, required this.callId});

  final int? line;
  final String callId;

  @override
  List<Object?> get props => [line, callId];
}

class _CallSignalingEventTransferAccepted extends _CallSignalingEvent {
  const _CallSignalingEventTransferAccepted({required this.line, required this.callId});

  final int? line;
  final String callId;

  @override
  List<Object?> get props => [line, callId];
}

class _CallSignalingEventTransferFailed extends _CallSignalingEvent {
  const _CallSignalingEventTransferFailed({required this.line, required this.callId, this.code});

  final int? line;
  final String callId;
  final int? code;

  @override
  List<Object?> get props => [line, callId, code];
}

class _CallSignalingEventNotifyRefer extends _CallSignalingEvent {
  const _CallSignalingEventNotifyRefer({
    required this.line,
    required this.callId,
    required this.notify,
    required this.subscriptionState,
    required this.state,
  });

  final int? line;

  final String callId;

  final String? notify;

  final SubscriptionState? subscriptionState;

  final ReferNotifyState state;

  @override
  List<Object?> get props => [line, callId, notify, subscriptionState, state];
}

class _CallSignalingEventNotifyUnknown extends _CallSignalingEvent {
  const _CallSignalingEventNotifyUnknown({
    required this.line,
    required this.callId,
    required this.notify,
    required this.subscriptionState,
    required this.contentType,
    required this.content,
  });

  final int? line;

  final String callId;

  final String? notify;

  final SubscriptionState? subscriptionState;

  final String? contentType;

  final String? content;

  @override
  List<Object?> get props => [line, callId, notify, subscriptionState, contentType, content];
}

class _GlobalEventNumberPresenceUpdate extends _GlobalEvent {
  const _GlobalEventNumberPresenceUpdate({required this.number, required this.presenceInfo});

  final String number;

  final List<SignalingPresenceInfo> presenceInfo;

  @override
  List<Object?> get props => [number, presenceInfo];
}

class _GlobalEventNumberDialogsUpdate extends _GlobalEvent {
  const _GlobalEventNumberDialogsUpdate({required this.number, required this.dialogInfos});

  final String number;

  final List<SignalingDialogInfo> dialogInfos;

  @override
  List<Object?> get props => [number, dialogInfos];
}

class _CallSignalingEventRegistration extends _CallSignalingEvent {
  const _CallSignalingEventRegistration(this.status, {this.code, this.reason, this.serviceUnreachable = false});

  final RegistrationStatus status;
  final int? code;
  final String? reason;
  final bool serviceUnreachable;

  @override
  List<Object?> get props => [status, code, reason, serviceUnreachable];
}

class _CallSignalingEventCallError extends _CallSignalingEvent {
  const _CallSignalingEventCallError({
    required this.line,
    required this.callId,
    required this.code,
    required this.reason,
  });

  final int? line;
  final String callId;
  final int code;
  final String reason;

  @override
  List<Object?> get props => [line, callId, code, reason];
}

// call push events

class _CallPushEventIncoming extends CallEvent {
  const _CallPushEventIncoming({
    required this.callId,
    required this.handle,
    this.displayName,
    required this.video,
    this.error,
  });

  final String callId;

  final CallkeepHandle handle;

  final String? displayName;

  final bool video;

  final CallkeepIncomingCallError? error;

  @override
  List<Object?> get props => [callId, handle, displayName, video, error];
}

// call control events

sealed class CallControlEvent extends CallEvent {
  const CallControlEvent();

  // Pure plans for the combined call actions. Each returns the ordered list of
  // primitive events the corresponding intent dispatches ([otherCallIds] comes
  // from [CallState.otherCallIds]), keeping the multi-step semantics
  // unit-testable without a full [CallBloc].

  /// "End & Answer" plan: end every other call, then answer [callId]. The user chose to end the
  /// others by answering this way, so their ends are the user's.
  static List<CallControlEvent> answerEndingOthersPlan(String callId, List<String> otherCallIds) => [
    for (final otherCallId in otherCallIds) CallControlEvent.ended(otherCallId, endedBy: CallkeepEndedBy.user),
    CallControlEvent.answered(callId),
  ];

  /// "Hold & Answer" plan: put every other call on hold, then answer [callId].
  static List<CallControlEvent> answerHoldingOthersPlan(String callId, List<String> otherCallIds) => [
    for (final otherCallId in otherCallIds) CallControlEvent.setHeld(otherCallId, true),
    CallControlEvent.answered(callId),
  ];

  /// Resume plan for the focused held call: put the other unheld answered
  /// calls on hold first ([otherCallIdsToHold], from
  /// [CallState.otherCallIdsToHold]) so only one call is live, then resume
  /// [callId]. With two calls this is the classic swap; switching which call
  /// is live is done by focusing its row and pressing Resume.
  static List<CallControlEvent> resumeHoldingOthersPlan(String callId, List<String> otherCallIdsToHold) => [
    for (final otherCallId in otherCallIdsToHold) CallControlEvent.setHeld(otherCallId, true),
    CallControlEvent.setHeld(callId, false),
  ];

  /// The single Answer intent for the focused ringing call: hold the other
  /// calls when at least one is answered (holdable), otherwise end them when
  /// any non-ringing one exists (e.g. an outgoing call that cannot be held
  /// yet), otherwise a plain answer. Another ringing incoming call is
  /// unaffected either way - it keeps ringing.
  static CallControlEvent answerFocused(
    String callId, {
    required bool hasHoldableOthers,
    required bool hasNonRingingOthers,
  }) {
    if (hasHoldableOthers) return CallControlEvent.answeredHoldingOthers(callId);
    if (hasNonRingingOthers) return CallControlEvent.answeredEndingOthers(callId);
    return CallControlEvent.answered(callId);
  }

  const factory CallControlEvent.started({
    int? line,
    String? generic,
    String? number,
    String? email,
    String? displayName,
    String? replaces,
    String? fromNumber,
    required bool video,
  }) = _CallControlEventStarted;

  const factory CallControlEvent.answered(String callId) = _CallControlEventAnswered;

  /// Focuses a call in the call list (list-based call screen). Pure UI state:
  /// sets [CallState.selectedCallId] so the action area acts on that call.
  const factory CallControlEvent.callSelected(String callId) = _CallControlEventCallSelected;

  /// The user tapped one of the two conversations the screen shows while a room
  /// stands: the room itself (any of its rows) or a call outside it. Unlike
  /// [callSelected] this acts - see the handler for why selection alone would
  /// be misleading there.
  const factory CallControlEvent.conversationSwitched(String callId) = _CallControlEventConversationSwitched;

  /// Answers [callId] after ending every other active call - the "End & Answer"
  /// action for a second incoming call, as a single intent.
  const factory CallControlEvent.answeredEndingOthers(String callId) = _CallControlEventAnsweredEndingOthers;

  /// Answers [callId] after putting every other active call on hold - the
  /// "Hold & Answer" action for a second incoming call, as a single intent.
  const factory CallControlEvent.answeredHoldingOthers(String callId) = _CallControlEventAnsweredHoldingOthers;

  /// Resumes the focused held call [callId] after putting the other live
  /// calls on hold, as a single intent (the Resume button on a held focus).
  const factory CallControlEvent.resumedHoldingOthers(String callId) = _CallControlEventResumedHoldingOthers;

  /// [endedBy]: who asks for the end - [CallkeepEndedBy.user] for a control the user pressed,
  /// [CallkeepEndedBy.app] (the default) when the app ends the call on its own. It is handed to
  /// `callkeep.endCall` and comes back with the platform's `performEndCall`.
  const factory CallControlEvent.ended(String callId, {CallkeepEndedBy endedBy}) = _CallControlEventEnded;

  const factory CallControlEvent.setHeld(String callId, bool onHold) = _CallControlEventSetHeld;

  const factory CallControlEvent.setMuted(String callId, bool muted) = _CallControlEventSetMuted;

  const factory CallControlEvent.sentDTMF(String callId, String key) = _CallControlEventSentDTMF;

  const factory CallControlEvent.cameraSwitched(String callId) = _CallControlEventCameraSwitched;

  const factory CallControlEvent.cameraEnabled(String callId, bool enabled) = _CallControlEventCameraEnabled;

  /// Shows the phone's screen to the far end of [callId] in place of the camera (Android).
  const factory CallControlEvent.screenShareStarted(String callId) = _CallControlEventScreenShareStarted;

  /// Stops the screen share of [callId] and gives the call its camera back, if it had it on.
  const factory CallControlEvent.screenShareStopped(String callId) = _CallControlEventScreenShareStopped;

  const factory CallControlEvent.audioDeviceSet(String callId, CallAudioDevice device) =
      _CallControlEventAudioDeviceSet;

  const factory CallControlEvent.failureShown(String callId) = _CallControlEventFailureShown;

  const factory CallControlEvent.blindTransferInitiated(String callId) = _CallControlEventBlindTransferInitiated;

  const factory CallControlEvent.blindTransferSubmitted({required String number}) =
      _CallControlEventBlindTransferSubmitted;

  const factory CallControlEvent.attendedTransferSubmitted({
    required ActiveCall referrerCall,
    required ActiveCall replacedCall,
  }) = _CallControlEventAttendedTransferSubmitted;

  const factory CallControlEvent.attendedRequestDeclined({required String callId, required String referId}) =
      _CallControlEventAttendedRequestDeclined;

  const factory CallControlEvent.attendedRequestApproved({required String referId, required String referTo}) =
      _CallControlEventAttendedRequestApproved;

  /// Merges the answered calls [callIds] into a conference room hosted by
  /// this client. Two or more are needed; the server takes one as well but
  /// the client does not offer it.
  const factory CallControlEvent.merged(List<String> callIds) = _CallControlEventMerged;

  /// Adds one more answered call to the room that already exists.
  const factory CallControlEvent.callAddedToRoom(String callId) = _CallControlEventCallAddedToRoom;

  /// Mutes or unmutes a participant for everyone in the room.
  const factory CallControlEvent.conferenceParticipantMuted(String callId, bool muted) =
      _CallControlEventConferenceParticipantMuted;

  /// Mutes or unmutes the host's own microphone towards the room.
  const factory CallControlEvent.conferenceSelfMuted(bool muted) = _CallControlEventConferenceSelfMuted;

  /// Publishes this client's camera to the room's video, or takes it off.
  const factory CallControlEvent.conferenceCameraEnabled(bool enabled) = _CallControlEventConferenceCameraEnabled;

  /// Switches the camera published to the room between the front and the rear.
  const factory CallControlEvent.conferenceCameraSwitched() = _CallControlEventConferenceCameraSwitched;

  /// Ends the conference and hangs up every leg.
  /// [endedBy]: who ends the room - the user's hang-up on the call screen passes
  /// [CallkeepEndedBy.user]; each leg's end carries it.
  const factory CallControlEvent.conferenceEnded({CallkeepEndedBy endedBy}) = _CallControlEventConferenceEnded;

  /// Calls [number] on behalf of [anchorCallId] to consult them before an
  /// attended transfer: the anchor is held, and given back if the
  /// consultation call does not come up.
  const factory CallControlEvent.attendedTransferCallPlaced({
    required String anchorCallId,
    required String number,
    String? displayName,
  }) = _CallControlEventAttendedTransferCallPlaced;

  /// The person went to the lists to choose whom to call for a call on the
  /// screen - a consultation, or somebody to bring in: the call screen steps
  /// aside for them, as for a transfer.
  const factory CallControlEvent.linkedCallPickingStarted() = _CallControlEventLinkedCallPickingStarted;

  /// Calls [number] into the conversation of [anchorCallId] - that call, or
  /// the room it is a leg of. The call joins once answered, and one that does
  /// not come up gives the conversation back.
  const factory CallControlEvent.participantCallPlaced({
    required String anchorCallId,
    required String number,
    String? displayName,
  }) = _CallControlEventParticipantCallPlaced;
}

class _CallControlEventStarted extends CallControlEvent with CallControlEventStartedMixin {
  const _CallControlEventStarted({
    this.line,
    this.generic,
    this.number,
    this.email,
    this.displayName,
    this.replaces,
    this.fromNumber,
    required this.video,
  });

  final int? line;

  @override
  final String? generic;

  @override
  final String? number;

  @override
  final String? email;

  final String? displayName;

  final String? replaces;

  final String? fromNumber;

  final bool video;

  @override
  List<Object?> get props => [line, generic, number, email, displayName, replaces, fromNumber, video];
}

class _CallControlEventAnswered extends CallControlEvent {
  const _CallControlEventAnswered(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventConversationSwitched extends CallControlEvent {
  const _CallControlEventConversationSwitched(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallControlEventCallSelected extends CallControlEvent {
  const _CallControlEventCallSelected(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventAnsweredEndingOthers extends CallControlEvent {
  const _CallControlEventAnsweredEndingOthers(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventAnsweredHoldingOthers extends CallControlEvent {
  const _CallControlEventAnsweredHoldingOthers(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventResumedHoldingOthers extends CallControlEvent {
  const _CallControlEventResumedHoldingOthers(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventEnded extends CallControlEvent {
  const _CallControlEventEnded(this.callId, {this.endedBy = CallkeepEndedBy.app});

  final String callId;
  final CallkeepEndedBy endedBy;

  @override
  List<Object?> get props => [callId, endedBy];
}

class _CallControlEventSetHeld extends CallControlEvent {
  const _CallControlEventSetHeld(this.callId, this.onHold);

  final String callId;

  final bool onHold;

  @override
  List<Object?> get props => [callId, onHold];
}

class _CallControlEventSetMuted extends CallControlEvent {
  const _CallControlEventSetMuted(this.callId, this.muted);

  final String callId;

  final bool muted;

  @override
  List<Object?> get props => [callId, muted];
}

class _CallControlEventSentDTMF extends CallControlEvent {
  const _CallControlEventSentDTMF(this.callId, this.key);

  final String callId;

  final String key;

  @override
  List<Object?> get props => [callId, key];
}

class _CallControlEventCameraSwitched extends CallControlEvent {
  const _CallControlEventCameraSwitched(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventCameraEnabled extends CallControlEvent {
  const _CallControlEventCameraEnabled(this.callId, this.enabled);

  final String callId;

  final bool enabled;

  @override
  List<Object?> get props => [callId, enabled];
}

class _CallControlEventScreenShareStarted extends CallControlEvent {
  const _CallControlEventScreenShareStarted(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventScreenShareStopped extends CallControlEvent {
  const _CallControlEventScreenShareStopped(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventAudioDeviceSet extends CallControlEvent {
  const _CallControlEventAudioDeviceSet(this.callId, this.device);

  final String callId;

  final CallAudioDevice device;

  @override
  List<Object?> get props => [callId, device];
}

class _CallControlEventFailureShown extends CallControlEvent {
  const _CallControlEventFailureShown(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventBlindTransferInitiated extends CallControlEvent {
  const _CallControlEventBlindTransferInitiated(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventBlindTransferSubmitted extends CallControlEvent {
  const _CallControlEventBlindTransferSubmitted({required this.number});

  final String number;

  @override
  List<Object?> get props => [number];
}

class _CallControlEventAttendedTransferSubmitted extends CallControlEvent {
  const _CallControlEventAttendedTransferSubmitted({required this.referrerCall, required this.replacedCall});

  final ActiveCall referrerCall;

  final ActiveCall replacedCall;

  @override
  List<Object?> get props => [referrerCall, replacedCall];
}

class _CallControlEventAttendedRequestDeclined extends CallControlEvent {
  const _CallControlEventAttendedRequestDeclined({required this.callId, required this.referId});

  final String callId;

  final String referId;

  @override
  List<Object?> get props => [callId, referId];
}

class _CallControlEventMerged extends CallControlEvent {
  const _CallControlEventMerged(this.callIds);

  final List<String> callIds;

  @override
  List<Object?> get props => [callIds];
}

class _CallControlEventCallAddedToRoom extends CallControlEvent {
  const _CallControlEventCallAddedToRoom(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallControlEventConferenceParticipantMuted extends CallControlEvent {
  const _CallControlEventConferenceParticipantMuted(this.callId, this.muted);

  final String callId;
  final bool muted;

  @override
  List<Object?> get props => [callId, muted];
}

class _CallControlEventConferenceCameraEnabled extends CallControlEvent {
  const _CallControlEventConferenceCameraEnabled(this.enabled);

  final bool enabled;

  @override
  List<Object?> get props => [enabled];
}

class _CallControlEventConferenceCameraSwitched extends CallControlEvent {
  const _CallControlEventConferenceCameraSwitched();

  @override
  List<Object?> get props => [];
}

class _CallControlEventConferenceSelfMuted extends CallControlEvent {
  const _CallControlEventConferenceSelfMuted(this.muted);

  final bool muted;

  @override
  List<Object?> get props => [muted];
}

class _CallControlEventConferenceEnded extends CallControlEvent {
  const _CallControlEventConferenceEnded({this.endedBy = CallkeepEndedBy.app});

  final CallkeepEndedBy endedBy;

  @override
  List<Object?> get props => [endedBy];
}

class _CallControlEventLinkedCallPickingStarted extends CallControlEvent {
  const _CallControlEventLinkedCallPickingStarted();

  @override
  List<Object?> get props => [];
}

class _CallControlEventParticipantCallPlaced extends CallControlEvent {
  const _CallControlEventParticipantCallPlaced({required this.anchorCallId, required this.number, this.displayName});

  final String anchorCallId;

  final String number;

  final String? displayName;

  @override
  List<Object?> get props => [anchorCallId, number, displayName];
}

class _CallControlEventAttendedTransferCallPlaced extends CallControlEvent {
  const _CallControlEventAttendedTransferCallPlaced({
    required this.anchorCallId,
    required this.number,
    this.displayName,
  });

  final String anchorCallId;

  final String number;

  final String? displayName;

  @override
  List<Object?> get props => [anchorCallId, number, displayName];
}

class _CallControlEventAttendedRequestApproved extends CallControlEvent {
  const _CallControlEventAttendedRequestApproved({required this.referId, required this.referTo});

  final String referId;

  final String referTo;

  @override
  List<Object?> get props => [referId, referTo];
}

mixin CallControlEventStartedMixin {
  String? get generic;

  String? get number;

  String? get email;

  CallkeepHandle get handle {
    if (generic != null) {
      return CallkeepHandle.generic(generic!);
    } else if (number != null) {
      return CallkeepHandle.number(number!);
    } else if (email != null) {
      return CallkeepHandle.email(email!);
    } else {
      throw StateError('one of generic, number or email parameters must be assign');
    }
  }
}

// call perform events

sealed class _CallPerformEvent extends CallEvent {
  _CallPerformEvent();

  factory _CallPerformEvent.started(
    String callId, {
    required CallkeepHandle handle,
    String? displayName,
    required bool video,
  }) = _CallPerformEventStarted;

  factory _CallPerformEvent.answered(String callId) = _CallPerformEventAnswered;

  factory _CallPerformEvent.ended(String callId, CallkeepEndedBy endedBy) = _CallPerformEventEnded;

  factory _CallPerformEvent.setHeld(String callId, bool onHold) = _CallPerformEventSetHeld;

  factory _CallPerformEvent.setMuted(String callId, bool muted) = _CallPerformEventSetMuted;

  factory _CallPerformEvent.sentDTMF(String callId, String key) = _CallPerformEventSentDTMF;

  factory _CallPerformEvent.audioDeviceSet(String callId, CallAudioDevice device) = _CallPerformEventAudioDeviceSet;

  factory _CallPerformEvent.audioDevicesUpdate(String callId, List<CallAudioDevice> devices) =
      _CallPerformEventAudioDevicesUpdate;

  final _performCompleter = Completer<bool>();

  Future<bool> get future => _performCompleter.future;

  void fulfill() => _performCompleter.isCompleted ? null : _performCompleter.complete(true);

  void fail() => _performCompleter.isCompleted ? null : _performCompleter.complete(false);
}

class _CallPerformEventStarted extends _CallPerformEvent {
  _CallPerformEventStarted(this.callId, {required this.handle, this.displayName, required this.video});

  final String callId;

  final CallkeepHandle handle;

  final String? displayName;

  final bool video;

  @override
  List<Object?> get props => [callId, handle, displayName, video];
}

class _CallPerformEventAnswered extends _CallPerformEvent {
  _CallPerformEventAnswered(this.callId);

  final String callId;

  @override
  List<Object?> get props => [callId];
}

class _CallPerformEventEnded extends _CallPerformEvent {
  _CallPerformEventEnded(this.callId, this.endedBy);

  final String callId;

  /// Who ended the call, as the platform says.
  final CallkeepEndedBy endedBy;

  @override
  List<Object?> get props => [callId, endedBy];
}

class _CallPerformEventSetHeld extends _CallPerformEvent {
  _CallPerformEventSetHeld(this.callId, this.onHold);

  final String callId;

  final bool onHold;

  @override
  List<Object?> get props => [callId, onHold];
}

class _CallPerformEventSetMuted extends _CallPerformEvent {
  _CallPerformEventSetMuted(this.callId, this.muted);

  final String callId;

  final bool muted;

  @override
  List<Object?> get props => [callId, muted];
}

class _CallPerformEventSentDTMF extends _CallPerformEvent {
  _CallPerformEventSentDTMF(this.callId, this.key);

  final String callId;

  final String key;

  @override
  List<Object?> get props => [callId, key];
}

class _CallPerformEventAudioDeviceSet extends _CallPerformEvent {
  _CallPerformEventAudioDeviceSet(this.callId, this.device);

  final String callId;

  final CallAudioDevice device;

  @override
  List<Object?> get props => [callId, device];
}

class _CallPerformEventAudioDevicesUpdate extends _CallPerformEvent {
  _CallPerformEventAudioDevicesUpdate(this.callId, this.devices);

  final String callId;

  final List<CallAudioDevice> devices;

  @override
  List<Object?> get props => [callId, devices];
}

// peer connection events

sealed class _PeerConnectionEvent extends CallEvent {
  const _PeerConnectionEvent();

  const factory _PeerConnectionEvent.signalingStateChanged(String callId, RTCSignalingState state) =
      _PeerConnectionEventSignalingStateChanged;

  const factory _PeerConnectionEvent.connectionStateChanged(String callId, RTCPeerConnectionState state) =
      _PeerConnectionEventConnectionStateChanged;

  const factory _PeerConnectionEvent.iceGatheringStateChanged(String callId, RTCIceGatheringState state) =
      _PeerConnectionEventIceGatheringStateChanged;

  const factory _PeerConnectionEvent.iceConnectionStateChanged(String callId, RTCIceConnectionState state) =
      _PeerConnectionEventIceConnectionStateChanged;

  const factory _PeerConnectionEvent.iceCandidateIdentified(String callId, RTCIceCandidate candidate) =
      _PeerConnectionEventIceCandidateIdentified;

  const factory _PeerConnectionEvent.streamAdded(String callId, MediaStream stream) = _PeerConnectionEventStreamAdded;

  const factory _PeerConnectionEvent.streamRemoved(String callId, MediaStream stream) =
      _PeerConnectionEventStreamRemoved;

  const factory _PeerConnectionEvent.renegotiationNeeded(String callId, int? lineId) =
      _PeerConnectionEventRenegotiationNeeded;
}

class _PeerConnectionEventSignalingStateChanged extends _PeerConnectionEvent {
  const _PeerConnectionEventSignalingStateChanged(this.callId, this.state);

  final String callId;

  final RTCSignalingState state;

  @override
  List<Object?> get props => [callId, state];
}

class _PeerConnectionEventConnectionStateChanged extends _PeerConnectionEvent {
  const _PeerConnectionEventConnectionStateChanged(this.callId, this.state);

  final String callId;

  final RTCPeerConnectionState state;

  @override
  List<Object?> get props => [callId, state];
}

class _PeerConnectionEventIceGatheringStateChanged extends _PeerConnectionEvent {
  const _PeerConnectionEventIceGatheringStateChanged(this.callId, this.state);

  final String callId;

  final RTCIceGatheringState state;

  @override
  List<Object?> get props => [callId, state];
}

class _PeerConnectionEventIceConnectionStateChanged extends _PeerConnectionEvent {
  const _PeerConnectionEventIceConnectionStateChanged(this.callId, this.state);

  final String callId;

  final RTCIceConnectionState state;

  @override
  List<Object?> get props => [callId, state];
}

class _PeerConnectionEventIceCandidateIdentified extends _PeerConnectionEvent {
  const _PeerConnectionEventIceCandidateIdentified(this.callId, this.candidate);

  final String callId;

  final RTCIceCandidate candidate;

  @override
  List<Object?> get props => [callId, candidate];
}

class _PeerConnectionEventStreamAdded extends _PeerConnectionEvent {
  const _PeerConnectionEventStreamAdded(this.callId, this.stream);

  final String callId;

  final MediaStream stream;

  @override
  List<Object?> get props => [callId, stream];
}

class _PeerConnectionEventStreamRemoved extends _PeerConnectionEvent {
  const _PeerConnectionEventStreamRemoved(this.callId, this.stream);

  final String callId;

  final MediaStream stream;

  @override
  List<Object?> get props => [callId, stream];
}

class _PeerConnectionEventRenegotiationNeeded extends _PeerConnectionEvent {
  const _PeerConnectionEventRenegotiationNeeded(this.callId, this.lineId);

  final String callId;

  final int? lineId;

  @override
  List<Object?> get props => [callId, lineId];
}

// call screen events

sealed class CallScreenEvent extends CallEvent {
  const CallScreenEvent();

  const factory CallScreenEvent.didPush() = _CallScreenEventDidPush;

  const factory CallScreenEvent.didPop() = _CallScreenEventDidPop;
}

class _CallScreenEventDidPush extends CallScreenEvent {
  const _CallScreenEventDidPush();
}

class _CallScreenEventDidPop extends CallScreenEvent {
  const _CallScreenEventDidPop();
}

// call configuration events

sealed class CallConfigEvent extends CallEvent {
  const CallConfigEvent();

  const factory CallConfigEvent.updated({required Duration monitorCheckInterval}) = _CallConfigEventUpdated;
}

class _CallConfigEventUpdated extends CallConfigEvent {
  const _CallConfigEventUpdated({required this.monitorCheckInterval});

  final Duration monitorCheckInterval;

  @override
  List<Object?> get props => [monitorCheckInterval];
}

class _RestoreAcceptedCall extends CallEvent {
  const _RestoreAcceptedCall({
    required this.line,
    required this.callId,
    required this.acceptedEvent,
    required this.acceptedTime,
    this.incomingCallEvent,
    this.remoteCameraEnabled,
    this.held = false,
    this.pendingUpdate,
  });

  final int line;
  final String callId;
  final AcceptedEvent acceptedEvent;
  final DateTime acceptedTime;
  final IncomingCallEvent? incomingCallEvent;

  /// The remote camera as the log last reported it, or null when it never did.
  final bool? remoteCameraEnabled;

  /// The call is on hold on the server.
  final bool held;

  /// An update of the far end the restored call answers, see
  /// [RestoreCallAction.pendingUpdate].
  final PendingCallUpdate? pendingUpdate;

  @override
  List<Object?> get props => [
    line,
    callId,
    acceptedEvent,
    acceptedTime,
    incomingCallEvent,
    remoteCameraEnabled,
    held,
    pendingUpdate,
  ];
}

// ─── Mutation events ────────────────────────────────────────────────────────
// Important: all operations that touch _peerConnectionManager, callkeep, or _signalingModule
// are dispatched through this single sequential transformer queue to ensure proper ordering and avoid race conditions.
//
// Previously events were only grouped by family like signaling** contoll** perform** but not queued together
// so it was possible for example start [signalingCallUpdating] [performEnd] [controlSetHeld] + bonus [renegotiate] at the same time
// and start modifying PC, acquire media tracks, updating callkeep in random order which caused a lot of hard to reproduce bugs and crashes.
// Now all these events are dispatched through the same queue so they are guaranteed to be processed one at a time in the order they were dispatched.

sealed class _CallMutationEvent extends CallEvent {
  const _CallMutationEvent();

  // _CallPerformEvent redirects
  const factory _CallMutationEvent.performStart(String callId, {required bool video}) = _CallMutationEventPerformStart;
  const factory _CallMutationEvent.performAnswer(String callId) = _CallMutationEventPerformAnswer;
  const factory _CallMutationEvent.performEnd(String callId, CallkeepEndedBy endedBy) = _CallMutationEventPerformEnd;
  const factory _CallMutationEvent.performSetHeld(String callId, bool onHold) = _CallMutationEventPerformSetHeld;
  const factory _CallMutationEvent.performSetMuted(String callId, bool muted) = _CallMutationEventPerformSetMuted;
  const factory _CallMutationEvent.performSendDTMF(String callId, String key) = _CallMutationEventPerformSendDTMF;
  const factory _CallMutationEvent.performSetAudioDevice(String callId, CallAudioDevice device) =
      _CallMutationEventPerformSetAudioDevice;

  // _CallControlEvent redirects
  const factory _CallMutationEvent.controlStart({
    required CallkeepHandle handle,
    required bool video,
    required String? displayName,
    required String? fromNumber,
    required String? fromReplaces,
  }) = _CallMutationEventControlStart;
  const factory _CallMutationEvent.controlAnswer(String callId) = _CallMutationEventControlAnswer;
  const factory _CallMutationEvent.controlEnd(String callId, CallkeepEndedBy endedBy) = _CallMutationEventControlEnd;
  const factory _CallMutationEvent.controlSetHeld(String callId, bool onHold) = _CallMutationEventControlSetHeld;
  const factory _CallMutationEvent.controlSetMuted(String callId, bool muted) = _CallMutationEventControlSetMuted;
  const factory _CallMutationEvent.controlSendDTMF(String callId, String key) = _CallMutationEventControlSendDTMF;
  const factory _CallMutationEvent.controlSwitchCamera(String callId) = _CallMutationEventControlSwitchCamera;
  const factory _CallMutationEvent.controlSetCameraEnabled(String callId, bool enabled) =
      _CallMutationEventControlSetCameraEnabled;

  // Screen share steps that touch a connection (see ScreenShareCoordinator)
  const factory _CallMutationEvent.screenShareAttach(Object attempt) = _CallMutationEventScreenShareAttach;
  const factory _CallMutationEvent.screenShareStop(ScreenShareStopReason reason) = _CallMutationEventScreenShareStop;
  const factory _CallMutationEvent.screenShareVerify(String callId) = _CallMutationEventScreenShareVerify;
  const factory _CallMutationEvent.controlBlindTransfer(String callId, {required int? line, required String number}) =
      _CallMutationEventControlBlindTransfer;
  const factory _CallMutationEvent.controlAttendedTransfer({
    required ActiveCall referrerCall,
    required ActiveCall replacedCall,
  }) = _CallMutationEventControlAttendedTransfer;
  const factory _CallMutationEvent.controlAttendedApprove({required String referId, required String referTo}) =
      _CallMutationEventControlAttendedApprove;
  const factory _CallMutationEvent.controlAttendedDecline({required String callId, required String referId}) =
      _CallMutationEventControlAttendedDecline;

  // _CallSignalingEvent redirects
  const factory _CallMutationEvent.signalingIncoming({
    required int? line,
    required String callId,
    required String caller,
    required String callee,
    String? callerDisplayName,
    String? referredBy,
    String? replaceCallId,
    bool? isFocus,
    JsepValue? jsep,
    bool? remoteVideo,
    required DateTime? offeredAt,
    required int? offerId,
  }) = _CallMutationEventSignalingIncoming;
  const factory _CallMutationEvent.signalingAccepted({required String callId, JsepValue? jsep}) =
      _CallMutationEventSignalingAccepted;
  const factory _CallMutationEvent.signalingDeclined({required String callId, required int code}) =
      _CallMutationEventSignalingDeclined;
  const factory _CallMutationEvent.signalingHangup({
    required String callId,
    required int code,
    required String reason,
    required bool wasHeld,
    bool declinedByUser,
  }) = _CallMutationEventSignalingHangup;
  const factory _CallMutationEvent.signalingCallUpdating({
    required String callId,
    required String caller,
    required String callee,
    required CallUpdateAttempt attempt,
    String? callerDisplayName,
    JsepValue? jsep,
  }) = _CallMutationEventSignalingCallUpdating;

  // _PeerConnectionEvent redirects
  const factory _CallMutationEvent.renegotiate(String callId, int? lineId) = _CallMutationEventRenegotiate;

  const factory _CallMutationEvent.resumeAfterPull(String callId, Object attempt) = _CallMutationEventResumeAfterPull;
  const factory _CallMutationEvent.trickleIce(String callId, RTCIceCandidate candidate) = _CallMutationEventTrickleIce;
  const factory _CallMutationEvent.iceGatheringComplete(String callId) = _CallMutationEventIceGatheringComplete;
  const factory _CallMutationEvent.iceConnectionFailed(String callId) = _CallMutationEventIceConnectionFailed;
  const factory _CallMutationEvent.restartIce(String callId) = _CallMutationEventRestartIce;

  // Slowlink (graceful media degradation) redirects
  const factory _CallMutationEvent.slowlinkDetected({
    required String callId,
    required bool uplink,
    required CallMediaKind media,
    required int lost,
  }) = _CallMutationEventSlowlinkDetected;
  const factory _CallMutationEvent.slowlinkCleared(String callId) = _CallMutationEventSlowlinkCleared;
  const factory _CallMutationEvent.slowlinkHidden(String callId) = _CallMutationEventSlowlinkHidden;

  // Push / restore redirects
  const factory _CallMutationEvent.restoreCall({
    required String callId,
    required int line,
    required DateTime acceptedTime,
    IncomingCallEvent? incomingCallEvent,
    required AcceptedEvent acceptedEvent,
    bool held,
    PendingCallUpdate? pendingUpdate,
  }) = _CallMutationEventRestoreCall;

  // conference: the host's intents, then what the server says of the room
  const factory _CallMutationEvent.controlMerge(List<String> callIds) = _CallMutationEventControlMerge;
  const factory _CallMutationEvent.controlConferenceAdd(String callId) = _CallMutationEventControlConferenceAdd;
  const factory _CallMutationEvent.controlMuteParticipant(String callId, bool muted) =
      _CallMutationEventControlMuteParticipant;
  const factory _CallMutationEvent.controlConferenceSelfMute(bool muted) = _CallMutationEventControlConferenceSelfMute;
  const factory _CallMutationEvent.controlConferenceEnd(CallkeepEndedBy endedBy) =
      _CallMutationEventControlConferenceEnd;

  // linked call: placing a call on behalf of another, and giving that one back
  // when the new call does not come up
  const factory _CallMutationEvent.controlLink({
    required String anchorCallId,
    required CallkeepHandle handle,
    required String? displayName,
    required LinkedCallPurpose purpose,
  }) = _CallMutationEventControlLink;
  const factory _CallMutationEvent.linkedCallJoin(String callId) = _CallMutationEventLinkedCallJoin;
  const factory _CallMutationEvent.linkedCallEnded(String callId) = _CallMutationEventLinkedCallEnded;
  const factory _CallMutationEvent.linkedCallDetach(String callId) = _CallMutationEventLinkedCallDetach;
  const factory _CallMutationEvent.conferenceOffer({
    required int room,
    required JsepValue jsep,
    required List<ConferenceParticipant> participants,
  }) = _CallMutationEventConferenceOffer;
  const factory _CallMutationEvent.conferenceRemoteCandidate(RTCIceCandidate? candidate) =
      _CallMutationEventConferenceRemoteCandidate;
  const factory _CallMutationEvent.conferenceUpdated({
    required int room,
    required List<ConferenceParticipant> participants,
  }) = _CallMutationEventConferenceUpdated;
  const factory _CallMutationEvent.conferenceFailed({int? room, required String reason, String? detail}) =
      _CallMutationEventConferenceFailed;
  const factory _CallMutationEvent.conferenceTerminated({int? room}) = _CallMutationEventConferenceTerminated;

  /// The session is back while the host is still on his way into the room:
  /// the server is asked for the room's offer again.
  const factory _CallMutationEvent.conferenceRejoin() = _CallMutationEventConferenceRejoin;

  /// A continuation of the room's own, taking its turn in the queue; see
  /// [ConferenceStep].
  const factory _CallMutationEvent.conferenceStep(ConferenceStep step) = _CallMutationEventConferenceStep;

  /// An event of the room's video (protocol section 18), for the room.
  const factory _CallMutationEvent.conferenceVideo(Event event) = _CallMutationEventConferenceVideo;
}

// ── perform variants ─────────────────────────────────────────────────────────

class _CallMutationEventPerformStart extends _CallMutationEvent {
  const _CallMutationEventPerformStart(this.callId, {required this.video});
  final String callId;
  final bool video;
  @override
  List<Object?> get props => [callId, video];
}

class _CallMutationEventPerformAnswer extends _CallMutationEvent {
  const _CallMutationEventPerformAnswer(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventPerformEnd extends _CallMutationEvent {
  const _CallMutationEventPerformEnd(this.callId, this.endedBy);
  final String callId;
  final CallkeepEndedBy endedBy;
  @override
  List<Object?> get props => [callId, endedBy];
}

class _CallMutationEventPerformSetHeld extends _CallMutationEvent {
  const _CallMutationEventPerformSetHeld(this.callId, this.onHold);
  final String callId;
  final bool onHold;
  @override
  List<Object?> get props => [callId, onHold];
}

class _CallMutationEventPerformSetMuted extends _CallMutationEvent {
  const _CallMutationEventPerformSetMuted(this.callId, this.muted);
  final String callId;
  final bool muted;
  @override
  List<Object?> get props => [callId, muted];
}

class _CallMutationEventPerformSendDTMF extends _CallMutationEvent {
  const _CallMutationEventPerformSendDTMF(this.callId, this.key);
  final String callId;
  final String key;
  @override
  List<Object?> get props => [callId, key];
}

class _CallMutationEventPerformSetAudioDevice extends _CallMutationEvent {
  const _CallMutationEventPerformSetAudioDevice(this.callId, this.device);
  final String callId;
  final CallAudioDevice device;
  @override
  List<Object?> get props => [callId, device];
}

// ── control variants ─────────────────────────────────────────────────────────

class _CallMutationEventControlStart extends _CallMutationEvent {
  const _CallMutationEventControlStart({
    required this.handle,
    required this.video,
    required this.displayName,
    required this.fromNumber,
    required this.fromReplaces,
  });
  final CallkeepHandle handle;
  final bool video;
  final String? displayName;
  final String? fromNumber;
  final String? fromReplaces;
  @override
  List<Object?> get props => [handle, video, displayName, fromNumber, fromReplaces];
}

class _CallMutationEventControlAnswer extends _CallMutationEvent {
  const _CallMutationEventControlAnswer(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventControlEnd extends _CallMutationEvent {
  const _CallMutationEventControlEnd(this.callId, this.endedBy);
  final String callId;
  final CallkeepEndedBy endedBy;
  @override
  List<Object?> get props => [callId, endedBy];
}

class _CallMutationEventControlSetHeld extends _CallMutationEvent {
  const _CallMutationEventControlSetHeld(this.callId, this.onHold);
  final String callId;
  final bool onHold;
  @override
  List<Object?> get props => [callId, onHold];
}

class _CallMutationEventControlSetMuted extends _CallMutationEvent {
  const _CallMutationEventControlSetMuted(this.callId, this.muted);
  final String callId;
  final bool muted;
  @override
  List<Object?> get props => [callId, muted];
}

class _CallMutationEventControlSendDTMF extends _CallMutationEvent {
  const _CallMutationEventControlSendDTMF(this.callId, this.key);
  final String callId;
  final String key;
  @override
  List<Object?> get props => [callId, key];
}

class _CallMutationEventControlSwitchCamera extends _CallMutationEvent {
  const _CallMutationEventControlSwitchCamera(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventControlSetCameraEnabled extends _CallMutationEvent {
  const _CallMutationEventControlSetCameraEnabled(this.callId, this.enabled);
  final String callId;
  final bool enabled;
  @override
  List<Object?> get props => [callId, enabled];
}

class _CallMutationEventScreenShareAttach extends _CallMutationEvent {
  const _CallMutationEventScreenShareAttach(this.attempt);

  /// The share attempt whose capture is ready; a newer one, or none, makes this a no-op.
  final Object attempt;
  @override
  List<Object?> get props => [attempt];
}

class _CallMutationEventScreenShareStop extends _CallMutationEvent {
  const _CallMutationEventScreenShareStop(this.reason);
  final ScreenShareStopReason reason;
  @override
  List<Object?> get props => [reason];
}

class _CallMutationEventScreenShareVerify extends _CallMutationEvent {
  const _CallMutationEventScreenShareVerify(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventControlBlindTransfer extends _CallMutationEvent {
  const _CallMutationEventControlBlindTransfer(this.callId, {required this.line, required this.number});
  final String callId;
  final int? line;
  final String number;
  @override
  List<Object?> get props => [callId, line, number];
}

class _CallMutationEventControlAttendedTransfer extends _CallMutationEvent {
  const _CallMutationEventControlAttendedTransfer({required this.referrerCall, required this.replacedCall});
  final ActiveCall referrerCall;
  final ActiveCall replacedCall;
  @override
  List<Object?> get props => [referrerCall, replacedCall];
}

class _CallMutationEventControlAttendedApprove extends _CallMutationEvent {
  const _CallMutationEventControlAttendedApprove({required this.referId, required this.referTo});
  final String referId;
  final String referTo;
  @override
  List<Object?> get props => [referId, referTo];
}

class _CallMutationEventControlAttendedDecline extends _CallMutationEvent {
  const _CallMutationEventControlAttendedDecline({required this.callId, required this.referId});
  final String callId;
  final String referId;
  @override
  List<Object?> get props => [callId, referId];
}

// ── signaling variants ───────────────────────────────────────────────────────

class _CallMutationEventSignalingIncoming extends _CallMutationEvent {
  const _CallMutationEventSignalingIncoming({
    required this.line,
    required this.callId,
    required this.caller,
    required this.callee,
    this.callerDisplayName,
    this.referredBy,
    this.replaceCallId,
    this.isFocus,
    this.jsep,
    this.remoteVideo,
    required this.offeredAt,
    required this.offerId,
  });
  final int? line;
  final String callId;
  final String caller;
  final String callee;
  final String? callerDisplayName;
  final String? referredBy;
  final String? replaceCallId;
  final bool? isFocus;
  final JsepValue? jsep;
  final bool? remoteVideo;

  /// See [_CallSignalingEventIncoming.offeredAt].
  final DateTime? offeredAt;

  /// See [_CallSignalingEventIncoming.offerId].
  final int? offerId;
  @override
  List<Object?> get props => [
    line,
    callId,
    caller,
    callee,
    callerDisplayName,
    referredBy,
    replaceCallId,
    isFocus,
    jsep,
    remoteVideo,
    offeredAt,
    offerId,
  ];
}

class _CallMutationEventSignalingAccepted extends _CallMutationEvent {
  const _CallMutationEventSignalingAccepted({required this.callId, this.jsep});
  final String callId;
  final JsepValue? jsep;
  @override
  List<Object?> get props => [callId, jsep];
}

class _CallMutationEventSignalingDeclined extends _CallMutationEvent {
  const _CallMutationEventSignalingDeclined({required this.callId, required this.code});
  final String callId;
  final int code;
  @override
  List<Object?> get props => [callId, code];
}

class _CallMutationEventSignalingHangup extends _CallMutationEvent {
  const _CallMutationEventSignalingHangup({
    required this.callId,
    required this.code,
    required this.reason,
    required this.wasHeld,
    this.declinedByUser = false,
  });
  final String callId;
  final int code;
  final String reason;

  /// Whether the hangup answers a decline made on this device ([QueuedTerminationRequest.declinedByUser]).
  final bool declinedByUser;

  /// Whether the bloc held the call when the hangup arrived. The mutation runs later and may
  /// find the call gone by then - ended from this side meanwhile - which is not the same as a
  /// call the bloc never held.
  final bool wasHeld;
  @override
  List<Object?> get props => [callId, code, reason, wasHeld, declinedByUser];
}

class _CallMutationEventSignalingCallUpdating extends _CallMutationEvent {
  const _CallMutationEventSignalingCallUpdating({
    required this.callId,
    required this.caller,
    required this.callee,
    required this.attempt,
    this.callerDisplayName,
    this.jsep,
  });
  final String callId;
  final String caller;
  final String callee;
  final String? callerDisplayName;
  final JsepValue? jsep;

  /// The attempt this stage ends.
  final CallUpdateAttempt attempt;
  @override
  List<Object?> get props => [callId, caller, callee, callerDisplayName, jsep, attempt];
}

// ── peer connection / ICE variants ───────────────────────────────────────────

class _CallMutationEventResumeAfterPull extends _CallMutationEvent {
  const _CallMutationEventResumeAfterPull(this.callId, this.attempt);
  final String callId;
  final Object attempt;
  @override
  List<Object?> get props => [callId, attempt];
}

class _CallMutationEventRenegotiate extends _CallMutationEvent {
  const _CallMutationEventRenegotiate(this.callId, this.lineId);
  final String callId;
  final int? lineId;
  @override
  List<Object?> get props => [callId, lineId];
}

class _CallMutationEventTrickleIce extends _CallMutationEvent {
  const _CallMutationEventTrickleIce(this.callId, this.candidate);
  final String callId;
  final RTCIceCandidate candidate;
  @override
  List<Object?> get props => [callId, candidate];
}

class _CallMutationEventIceGatheringComplete extends _CallMutationEvent {
  const _CallMutationEventIceGatheringComplete(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventIceConnectionFailed extends _CallMutationEvent {
  const _CallMutationEventIceConnectionFailed(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventRestartIce extends _CallMutationEvent {
  const _CallMutationEventRestartIce(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventSlowlinkDetected extends _CallMutationEvent {
  const _CallMutationEventSlowlinkDetected({
    required this.callId,
    required this.uplink,
    required this.media,
    required this.lost,
  });
  final String callId;
  final bool uplink;
  final CallMediaKind media;
  final int lost;
  @override
  List<Object?> get props => [callId, uplink, media, lost];
}

class _CallMutationEventSlowlinkCleared extends _CallMutationEvent {
  const _CallMutationEventSlowlinkCleared(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventSlowlinkHidden extends _CallMutationEvent {
  const _CallMutationEventSlowlinkHidden(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

// ── push / restore variants ──────────────────────────────────────────────────

class _CallMutationEventRestoreCall extends _CallMutationEvent {
  const _CallMutationEventRestoreCall({
    required this.callId,
    required this.line,
    required this.acceptedTime,
    this.incomingCallEvent,
    required this.acceptedEvent,
    this.held = false,
    this.pendingUpdate,
  });
  final String callId;
  final int line;
  final DateTime acceptedTime;
  final IncomingCallEvent? incomingCallEvent;
  final AcceptedEvent acceptedEvent;
  final bool held;
  final PendingCallUpdate? pendingUpdate;
  @override
  List<Object?> get props => [callId, line, acceptedTime, incomingCallEvent, acceptedEvent, held, pendingUpdate];
}

/// The mutations of the conference room: each is one step of
/// [ConferenceRoom], which the queue hands it to (see
/// `call_conference_event_mapping.dart`).
sealed class _ConferenceMutationEvent extends _CallMutationEvent {
  const _ConferenceMutationEvent();
}

class _CallMutationEventControlMerge extends _ConferenceMutationEvent {
  const _CallMutationEventControlMerge(this.callIds);
  final List<String> callIds;
  @override
  List<Object?> get props => [callIds];
}

class _CallMutationEventControlConferenceAdd extends _ConferenceMutationEvent {
  const _CallMutationEventControlConferenceAdd(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventControlMuteParticipant extends _ConferenceMutationEvent {
  const _CallMutationEventControlMuteParticipant(this.callId, this.muted);
  final String callId;
  final bool muted;
  @override
  List<Object?> get props => [callId, muted];
}

class _CallMutationEventControlConferenceSelfMute extends _ConferenceMutationEvent {
  const _CallMutationEventControlConferenceSelfMute(this.muted);
  final bool muted;
  @override
  List<Object?> get props => [muted];
}

class _CallMutationEventControlConferenceEnd extends _ConferenceMutationEvent {
  const _CallMutationEventControlConferenceEnd(this.endedBy);
  final CallkeepEndedBy endedBy;
  @override
  List<Object?> get props => [endedBy];
}

class _CallMutationEventConferenceOffer extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceOffer({required this.room, required this.jsep, required this.participants});
  final int room;
  final JsepValue jsep;
  final List<ConferenceParticipant> participants;
  @override
  List<Object?> get props => [room, jsep, participants];
}

class _CallMutationEventConferenceRemoteCandidate extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceRemoteCandidate(this.candidate);
  final RTCIceCandidate? candidate;
  @override
  List<Object?> get props => [candidate];
}

class _CallMutationEventConferenceUpdated extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceUpdated({required this.room, required this.participants});
  final int room;
  final List<ConferenceParticipant> participants;
  @override
  List<Object?> get props => [room, participants];
}

class _CallMutationEventConferenceFailed extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceFailed({this.room, required this.reason, this.detail});
  final int? room;
  final String reason;
  final String? detail;
  @override
  List<Object?> get props => [room, reason, detail];
}

class _CallMutationEventConferenceTerminated extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceTerminated({this.room});
  final int? room;
  @override
  List<Object?> get props => [room];
}

class _CallMutationEventConferenceVideo extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceVideo(this.event);

  final Event event;

  @override
  List<Object?> get props => [event];
}

class _CallMutationEventConferenceStep extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceStep(this.step);

  final ConferenceStep step;

  @override
  List<Object?> get props => [step];
}

class _CallMutationEventConferenceRejoin extends _ConferenceMutationEvent {
  const _CallMutationEventConferenceRejoin();
  @override
  List<Object?> get props => const [];
}

class _CallMutationEventControlLink extends _CallMutationEvent {
  const _CallMutationEventControlLink({
    required this.anchorCallId,
    required this.handle,
    required this.displayName,
    required this.purpose,
  });
  final String anchorCallId;
  final CallkeepHandle handle;
  final String? displayName;
  final LinkedCallPurpose purpose;
  @override
  List<Object?> get props => [anchorCallId, handle, displayName, purpose];
}

class _CallMutationEventLinkedCallJoin extends _CallMutationEvent {
  const _CallMutationEventLinkedCallJoin(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventLinkedCallEnded extends _CallMutationEvent {
  const _CallMutationEventLinkedCallEnded(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}

class _CallMutationEventLinkedCallDetach extends _CallMutationEvent {
  const _CallMutationEventLinkedCallDetach(this.callId);
  final String callId;
  @override
  List<Object?> get props => [callId];
}
