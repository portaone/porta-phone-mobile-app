import 'package:equatable/equatable.dart';

import 'call_audio_config.dart';
import 'call_pull_video_strategy.dart';
import '../peer_connection_settings.dart';
import 'encoding_config.dart';
import 'ice_config.dart';

/// Configuration for call-related features, including encoding,
/// transfer capabilities, and PeerConnection settings.
class CallConfig extends Equatable {
  const CallConfig({
    required this.capabilities,
    required this.encoding,
    required this.peerConnection,
    this.ice = const IceConfig(),
    this.audio = const CallAudioConfig(),
  });

  final CallCapabilitiesConfig capabilities;
  final EncodingConfig encoding;
  final PeerConnectionSettings peerConnection;

  /// What this deployment decided about `turns:` certificate verification.
  final IceConfig ice;

  /// What this deployment decided about a call's audio output.
  final CallAudioConfig audio;

  @override
  List<Object?> get props => [capabilities, encoding, peerConnection, ice, audio];
}

/// UI-level configuration for call features.
///
/// Controls visibility of call-related UI elements (e.g., video toggle, transfer buttons).
/// Does **not** enforce restrictions at signaling or SDP level.
///
/// Note: Incoming video calls or feature negotiation (e.g., via SDP) are not affected.
/// To apply restrictions on protocol level, integrate with `SDPMunger` or similar logic.
class CallCapabilitiesConfig extends Equatable {
  const CallCapabilitiesConfig({
    this.isVideoCallEnabled = true,
    this.isAudioToVideoSwitchEnabled = true,
    this.isBlindTransferEnabled = true,
    this.isAttendedTransferEnabled = true,
    this.callPullVideoStrategy = CallPullVideoStrategy.softMute,
    this.isPeerMessageEnabled = false,
    this.isConferenceEnabled = false,
    this.isConferenceRejoinEnabled = false,
    this.isConferenceVideoEnabled = false,
    this.isUpdateDeclineEnabled = false,
    this.isHoldAfterPullEnabled = false,
  });

  /// Whether the UI should show video call functionality.
  ///
  /// If `true`, video call features and related UI elements are enabled and visible.
  final bool isVideoCallEnabled;

  /// Whether the user can switch from an audio call to a video call during an active call.
  ///
  /// If `true`, the UI allows transitioning from audio to video.
  final bool isAudioToVideoSwitchEnabled;

  /// Whether blind transfer is available in the UI.
  ///
  /// If `true`, the user can transfer the call to another number without speaking to the recipient beforehand.
  final bool isBlindTransferEnabled;

  /// Whether attended transfer is available in the UI.
  ///
  /// If `true`, the user can talk to the recipient before transferring the call.
  final bool isAttendedTransferEnabled;

  /// How the pull of a video call is handled (soft-mute by default).
  final CallPullVideoStrategy callPullVideoStrategy;

  /// Whether the remote core supports the `peer_message` app-to-app side channel.
  ///
  /// Gated by the core version: an older core rejects an unknown `peer_message`
  /// request by tearing down the whole signaling socket (code 4600), so the
  /// in-call media_state signal must only be sent when this is `true`.
  final bool isPeerMessageEnabled;

  /// Whether the UI should offer merging established calls into a conference.
  ///
  /// Reflects the capability the deployment advertises, nothing else: where it
  /// is absent the backend refuses a merge outright, so the control could only
  /// ever fail. Defaults to `false` so a backend that says nothing hides it.
  final bool isConferenceEnabled;

  /// Whether the remote core has the `conference_rejoin` request, which puts
  /// the host back into a running room after his connection to it was lost.
  ///
  /// Gated by the core version for the same reason as [isPeerMessageEnabled]:
  /// an older core answers the unknown request by closing the signaling socket
  /// (code 4600), and the room is still there on the handshake that follows.
  /// Where it is `false` a lost room is ended and its calls handed back.
  ///
  /// Temporary: it goes together with [CoreInfo.supportsConferenceRejoin],
  /// once no accepted core is older than the one that has the request.
  // TODO(WT-2084): remove together with CoreInfo.supportsConferenceRejoin.
  final bool isConferenceRejoinEnabled;

  /// Whether the remote core gives a conference a video room (`conference_video` of the system
  /// info): video calls can then be merged, and the room carries everyone's camera.
  final bool isConferenceVideoEnabled;

  /// Whether the remote core takes `decline_update` (`decline_update` of the system info): an
  /// update of the far end that offers no voice codec the person enabled is then refused with 488
  /// and the call keeps its media.
  ///
  /// Where it is `false` such an update is answered as any other: a core without the request
  /// closes the signaling on it, and the call would be lost over the refusal.
  final bool isUpdateDeclineEnabled;

  /// Whether a call pulled while the other device held it is held from this one (the SIP plugin
  /// version of the gateway in the system info, `SipVersion.resumesNarrowedCalls`).
  ///
  /// Where it is `false` such a call is resumed by the offer of the pull instead: an older gateway
  /// does not resume it on unhold, so holding it would leave the far end on hold for good.
  final bool isHoldAfterPullEnabled;

  @override
  List<Object?> get props => [
    isVideoCallEnabled,
    isAudioToVideoSwitchEnabled,
    isBlindTransferEnabled,
    isAttendedTransferEnabled,
    callPullVideoStrategy,
    isPeerMessageEnabled,
    isConferenceEnabled,
    isConferenceRejoinEnabled,
    isConferenceVideoEnabled,
    isUpdateDeclineEnabled,
    isHoldAfterPullEnabled,
  ];
}
