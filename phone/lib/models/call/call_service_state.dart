import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/extensions/extensions.dart';

import 'call_status.dart';
import 'registration_rejection.dart';
import 'signaling_client_status.dart';

part 'call_service_state.freezed.dart';

enum NetworkStatus { changing, available, none }

@freezed
class CallServiceState with _$CallServiceState {
  const CallServiceState({
    this.signalingClientStatus = SignalingClientStatus.connecting,
    this.registration,
    this.registrationIsCurrent = false,
    this.networkStatus,
    this.lastSignalingClientConnectError,
    this.lastSignalingClientDisconnectError,
    this.lastSignalingDisconnectCode,
  });

  final SignalingClientStatus signalingClientStatus;

  /// Represents the current registration status of the signaling client.
  ///
  /// This status is updated based on signaling-related events, such as:
  /// - `onDisconnect`: triggered when the signaling connection is lost.
  /// - `_onHandshakeSignalingEventState`: triggered during handshake updates.
  /// - `RegisteringEvent` / `RegisteredEvent`: indicate ongoing or successful registration.
  /// - `RegistrationFailedEvent`: indicates registration failure.
  /// - `UnregisteringEvent` / `UnregisteredEvent`: indicate ongoing or completed unregistration.
  ///
  /// The `registration` field reflects the most recent registration state of the signaling client.
  final Registration? registration;

  /// Whether [registration] was reported over the signaling connection the app has now: by
  /// its handshake or by an event that came over it. A disconnect makes it false until the
  /// next handshake, while [registration] keeps the last state the server reported, so the
  /// reactions to a registration change compare against it across a reconnect. What is
  /// decided for the account right now - such as refusing a call at once on a failed
  /// registration - asks this too: a failure of a lost connection may no longer hold.
  final bool registrationIsCurrent;

  final NetworkStatus? networkStatus;

  final Object? lastSignalingClientConnectError;

  final Object? lastSignalingClientDisconnectError;

  final int? lastSignalingDisconnectCode;

  /// The recognised reason behind a failed registration, if the refusal is one
  /// the app knows how to describe. Meaningful only while [status] reports a
  /// registration problem; every other state leaves it unspecified.
  RegistrationRejection get registrationRejection => registration?.status.isFailed == true
      ? RegistrationRejection.of(
          registration?.code,
          registration?.reason,
          serviceUnreachable: registration?.serviceUnreachable ?? false,
        )
      : RegistrationRejection.unspecified;

  CallStatus get status {
    final lastSignalingDisconnectCode = this.lastSignalingDisconnectCode;

    if (networkStatus == NetworkStatus.none) {
      return CallStatus.connectivityNone;
    } else if (lastSignalingClientConnectError != null) {
      return CallStatus.connectError;
    } else if (registration?.status.isUnregistered == true) {
      return CallStatus.appUnregistered;
    } else if (registration?.status.isFailed == true) {
      return CallStatus.connectIssue;
    } else if (lastSignalingDisconnectCode != null) {
      return CallStatus.connectIssue;
    } else if (signalingClientStatus.isConnect && registration?.status.isRegistered == true) {
      return CallStatus.ready;
    } else {
      return CallStatus.inProgress;
    }
  }
}
