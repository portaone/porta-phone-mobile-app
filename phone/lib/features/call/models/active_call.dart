import 'package:collection/collection.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/models/models.dart';

import 'call_network_quality.dart';
import 'call_transition.dart';
import 'ice_connection_issue.dart';
import 'jsep_value.dart';
import 'call_processing_status.dart';
import 'transfer.dart';

part 'active_call.freezed.dart';

@freezed
class ActiveCall with _$ActiveCall implements CallEntry {
  ActiveCall({
    required this.direction,
    required this.line,
    required this.callId,
    required this.handle,
    required this.createdTime,
    required this.video,
    required this.processingStatus,
    this.videoPermissionDenied = false,
    this.frontCamera = true,
    this.held = false,
    this.muted = false,
    this.updating = false,
    this.pullSettling = false,
    this.incomingOffer,
    this.displayName,
    this.fromReferId,
    this.fromReplaces,
    this.fromNumber,
    this.acceptedTime,
    this.hungUpTime,
    this.transfer,
    this.failure,
    this.localStream,
    this.remoteStream,
    this.remoteCameraEnabled,
    this.transition,
    this.peerReportedConferenceMute,
    this.peerReportedConferenceHostAway,
    this.iceCandidates = const [],
    this.iceConnectionIssue,
    this.networkQuality,
    this.earlyMedia = false,
  });

  @override
  final CallDirection direction;

  @override
  final int? line;

  @override
  final String callId;

  final CallkeepHandle handle;

  final DateTime createdTime;

  /// Whether the user has explicitly enabled the local camera for this call.
  ///
  /// This is local camera intent, not remote SDP capability. It is set only by
  /// user actions (the camera control event) and initial media setup.
  /// Never derive it from a remote SDP offer — that is what [remoteVideo] is for.
  final bool video;

  /// Set when an incoming video call was answered audio-only because camera
  /// permission was denied. Drives the camera-button hint that routes the user
  /// to app settings. It is a best-effort hint: the button re-checks the live
  /// permission on tap, so a stale value cannot send a user with granted
  /// permission to settings.
  final bool videoPermissionDenied;

  final CallProcessingStatus processingStatus;

  final bool? frontCamera;

  final bool held;

  final bool muted;

  final bool updating;

  /// A pulled call whose negotiations after the pull have not settled yet
  /// (`PullSettleLock`): its controls wait, as a hold or unhold sent now could
  /// cross one of the server's re-INVITEs and be dropped by the gateway.
  final bool pullSettling;

  final JsepValue? incomingOffer;

  final String? displayName;

  final String? fromReferId;

  final String? fromReplaces;

  final String? fromNumber;

  @override
  final DateTime? acceptedTime;

  @override
  final DateTime? hungUpTime;

  final Transfer? transfer;

  final Object? failure;

  final MediaStream? localStream;

  final MediaStream? remoteStream;

  /// Whether the remote side says it sends a picture, delivered via the
  /// media_state signaling event: its camera state, and no video while it
  /// holds the call. `null` until the remote side reports anything. Soft
  /// mute keeps the negotiated video track alive (black frames), and with
  /// music on hold the switch keeps the call `sendrecv` while no video comes,
  /// so the track alone cannot tell whether a picture is coming - this flag
  /// can.
  final bool? remoteCameraEnabled;

  /// What this call is waiting for the server to answer, if anything.
  ///
  /// An operation in flight rather than something the call is: it decides
  /// whether the room stands aside for this call ([CallState.liveCallsOutsideRoom])
  /// and what its connection carries ([CallState.audioFor]), and each of its
  /// values says what has to arrive before it is over. `null` is a settled
  /// call - which is what a refused request leaves behind, since a request the
  /// server would not take changed nothing.
  final CallTransition? transition;

  /// Whether the room has let this call go and the hold that makes it an
  /// ordinary one has not been answered; see [CallTransition.leavingRoom].
  bool get leavingRoom => transition == CallTransition.leavingRoom;

  /// What the other party of this call last said about a room-wide mute they
  /// have applied to it, over `peer_message`. `null` until they say anything.
  ///
  /// A claim about this call, not this client's own state: a conference is
  /// the host's alone and the server tells a muted participant nothing, so
  /// there is nothing here to check it against. It is shown and it ends with
  /// the call; nothing functional hangs on it.
  final bool? peerReportedConferenceMute;

  /// Whether the other party of this call says they have stepped aside from
  /// the room they host, for a call of their own.
  ///
  /// A claim about this call on the same terms as [peerReportedConferenceMute]:
  /// nothing here can check it, it is shown as somebody's word, and it ends
  /// with the call.
  final bool? peerReportedConferenceHostAway;

  final List<RTCIceCandidate> iceCandidates;

  final IceConnectionIssue? iceConnectionIssue;

  /// Transient media-degradation indicator from Janus `slowlink` events.
  /// Null when the media is healthy; auto-cleared once slowlink events stop.
  final CallNetworkQuality? networkQuality;

  /// Whether the remote side already streams audio to this outgoing call before
  /// it is answered (early media: a network ringback, an announcement, an IVR).
  ///
  /// Set only once the remote description carrying that media has actually been
  /// applied - an event alone is not enough, since a missing peer connection or
  /// a failed description leaves the call silent and the local ringback needed.
  /// Once set, the local ringback must not be started again: a provisional
  /// ringing answer can still arrive afterwards and would otherwise play the
  /// bundled tone on top of the network one.
  final bool earlyMedia;

  @override
  bool get isIncoming => direction == CallDirection.incoming;

  @override
  bool get isOutgoing => direction == CallDirection.outgoing;

  @override
  bool get wasAccepted => acceptedTime != null;

  /// An incoming call that is still ringing - offered but not yet accepted.
  bool get isIncomingRinging => isIncoming && !wasAccepted;

  /// An incoming call that has only rung on this device: not accepted, and no
  /// answer started here - ringing, or ending without one. An answer submitted,
  /// media set up for it or a restored answered call is not, even before the
  /// accept arrives: the call is this device's own from then on.
  bool get isRingingOnly => isIncomingRinging && _ringingOnlyStatuses.contains(processingStatus);

  static const _ringingOnlyStatuses = {
    CallProcessingStatus.incomingFromPush,
    CallProcessingStatus.incomingFromOffer,
    CallProcessingStatus.disconnecting,
  };

  /// The status of this incoming call while it rings with no answer submitted, read from what the
  /// call has: its offer is here, or it is known by its push alone. Where a call returns to when an
  /// answer submitted for it did not go through.
  CallProcessingStatus get incomingRingingStatus =>
      incomingOffer != null ? CallProcessingStatus.incomingFromOffer : CallProcessingStatus.incomingFromPush;

  /// A call registered from a push whose offer never arrived as a live
  /// event, whichever of the answer's steps it has reached meanwhile: the
  /// answer waits for the offer and times out without it. The handshake plan
  /// delivers the offer from the call's log to such a call.
  bool get awaitsOffer =>
      incomingOffer == null &&
      switch (processingStatus) {
        CallProcessingStatus.incomingFromPush ||
        CallProcessingStatus.incomingSubmittedAnswer ||
        CallProcessingStatus.incomingPerformingStarted => true,
        _ => false,
      };

  @override
  bool get wasHungUp => hungUpTime != null;

  /// The answer default for an incoming [offer]: a video offer is answered
  /// with video unless the caller has since reported the camera off.
  /// [remoteVideo] is the caller's last reported camera state, `null` while
  /// nothing was reported.
  static bool incomingVideo(JsepValue? offer, bool? remoteVideo) => (offer?.hasVideo ?? false) && (remoteVideo ?? true);

  /// This call as the caller's [offer] describes it: the offer, its [line],
  /// the answer default and the caller's camera state. Every place that learns
  /// of an incoming offer applies it this way - the fast path that wakes an
  /// answer already waiting for the offer and the queued incoming mutation -
  /// so the answer opens the same media whichever of them runs first. An
  /// event re-delivered without a jsep keeps the offer already stored.
  ActiveCall withIncomingOffer(JsepValue? offer, {required int? line, bool? remoteVideo}) {
    final resolvedOffer = offer ?? incomingOffer;
    return copyWith(
      incomingOffer: resolvedOffer,
      line: line,
      video: incomingVideo(resolvedOffer, remoteVideo),
      remoteCameraEnabled: remoteVideo ?? remoteCameraEnabled,
    );
  }

  /// Whether the remote peer is expected to send (or is already sending) video.
  ///
  /// Returns `true` when the remote stream contains at least one video track
  /// (confirmed by WebRTC). Falls back to the logical [video] flag when the
  /// stream is absent or audio-only. Note [video] is the LOCAL camera intent
  /// (see its doc), used here only as a provisional proxy until the remote
  /// tracks confirm; the authoritative remote signal is [remoteCameraEnabled].
  /// The fallback covers the window between the SDP
  /// negotiation completing and the first video frame arriving, which is
  /// especially common after a glare-resolution rollback where [onAddStream]
  /// does not re-fire for the updated stream and only [onAddTrack] signals the
  /// new video track.
  /// An explicit remote camera-off report ([remoteCameraEnabled] == false)
  /// overrides both: a soft-muted remote track keeps delivering black frames,
  /// which must not present the call as a video call.
  bool get remoteVideo {
    if (remoteCameraEnabled == false) return false;
    return (remoteStream?.getVideoTracks().isNotEmpty ?? false) || video;
  }

  /// Indicates whether the [localStream] contains at least one video track.
  ///
  /// This checks for the physical existence of a track in the stream, ignoring its
  /// current [MediaStreamTrack.enabled] state. This distinction is crucial for
  /// correct state comparison, as tracks are mutable objects.
  bool get hasLocalVideoTrack => localStream?.getVideoTracks().isNotEmpty ?? false;

  /// Determines whether the local camera is effectively active and should be displayed.
  ///
  /// This is the primary flag for UI visibility. It evaluates to `true` only if:
  /// 1. The user has explicitly enabled video (logical state [video] is `true`).
  /// 2. A valid video track exists in the [localStream] (technical state [hasLocalVideoTrack] is `true`).
  bool get isCameraActive =>
      video && hasLocalVideoTrack && localStream?.getVideoTracks().any((track) => track.enabled) == true;

  /// Whether the far end gets the camera's picture: the camera is active and the call is not held
  /// here - a held call sends no video, so a camera turned on while it is held shows only after the
  /// resume.
  bool get isCameraSent => isCameraActive && !held;
}

extension ActiveCallIterableExtension<T extends ActiveCall> on Iterable<T> {
  T get current => lastWhere((activeCall) => !activeCall.held, orElse: () => last);

  List<T> get nonCurrent => where((activeCall) => activeCall != current).toList();

  T? get blindTransferPickingCall => firstWhereOrNull((activeCall) => activeCall.transfer is BlindTransferInitiated);

  /// The calls answering acts upon - everything except the still-ringing
  /// incoming ones (they keep ringing; the rest is held or ended).
  List<T> get nonIncomingRinging => where((activeCall) => !activeCall.isIncomingRinging).toList();

  /// The most concerning media-degradation indicator across all calls, for the
  /// global toolbar status line: an active (non-recovered) warning beats a
  /// recovered confirmation, then the higher severity wins. `null` when every
  /// stream is healthy.
  CallNetworkQuality? get worstNetworkQuality {
    CallNetworkQuality? worst;
    for (final call in this) {
      final quality = call.networkQuality;
      if (quality == null) continue;
      int score(CallNetworkQuality q) => q.recovered ? -1 : q.severity.index;
      if (worst == null || score(quality) > score(worst)) worst = quality;
    }
    return worst;
  }

  /// The first real media failure across all calls; failures take precedence
  /// over degradation warnings on the toolbar status line.
  IceConnectionIssue? get firstIceConnectionIssue =>
      firstWhereOrNull((activeCall) => activeCall.iceConnectionIssue != null)?.iceConnectionIssue;
}
