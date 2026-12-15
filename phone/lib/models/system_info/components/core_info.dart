import 'package:equatable/equatable.dart';
import 'package:pub_semver/pub_semver.dart';

import 'group_mms_info.dart';
import 'mobile_remote_logging_info.dart';
import 'sms_info.dart';

class CoreInfo with Equatable {
  CoreInfo({
    required this.version,
    this.iceServersConfigured = false,
    this.notificationDeletedRetentionDays,
    this.mobileRemoteLogging,
    this.conferenceVideo = false,
    this.declineUpdate = false,
    this.groupMms = GroupMmsInfo.none,
    this.sms = SmsInfo.none,
  });

  final Version version;

  /// Whether the deployment bundles its own STUN/TURN servers, which the app
  /// then loads from the core instead of falling back to a public STUN server.
  final bool iceServersConfigured;

  /// For how many days the core reports a deleted notification in the
  /// notification updates: 0 for without limit, null for a core that reports
  /// none. A stored copy of the notifications older than that may hold some
  /// deleted since.
  ///
  /// Not null is also the one sign that the core reports deleted notifications
  /// at all (`include_deleted`): a core that does always sends the field, 0
  /// when no retention is set, and an older one sends neither and refuses the
  /// parameter as an unknown field. The core version does not tell: the change
  /// was released under a version that builds without it carry too.
  final int? notificationDeletedRetentionDays;

  /// Whether and how the app sends its logs to the core; null for a core that
  /// does not offer it, which the app treats as remote logging disabled.
  final MobileRemoteLoggingInfo? mobileRemoteLogging;

  /// Whether conferences carry video and screen sharing (`core.conference_video`):
  /// conferences are on and the media server loads its video room. False for a
  /// core that does not report it. A hint, not a guarantee: a conference whose
  /// video room could not be made goes on with audio only.
  final bool conferenceVideo;

  /// Whether the core and its media server take `decline_update`, the refusal
  /// of an update of the far end (`core.decline_update`). False for a core that
  /// does not report it: such a core does not know the request and closes the
  /// signaling on it, so the app must not send it there.
  final bool declineUpdate;

  /// Whether new group MMS conversations can be started, and with how many
  /// recipients (`core.group_mms`). [GroupMmsInfo.none] for a core that does
  /// not report it: such a core has no group topics, so the app joins none.
  final GroupMmsInfo groupMms;

  /// What a one-to-one SMS may be sent from (`core.sms`). [SmsInfo.none] for a
  /// core that does not report it, which allows every number of the user.
  final SmsInfo sms;

  @override
  List<Object?> get props => [
    version,
    iceServersConfigured,
    notificationDeletedRetentionDays,
    mobileRemoteLogging,
    conferenceVideo,
    declineUpdate,
    groupMms,
    sms,
  ];

  @override
  bool get stringify => true;

  /// Returns true if the actual version is allowed by the constraint.
  bool verifyVersion(VersionConstraint constraint) {
    return constraint.allows(version);
  }

  /// Returns true if the actual version is allowed by the constraint.
  /// Using a string representation of the constraint. e.g. '>=0.7.0-alpha <2.0.0'.
  bool verifyVersionStr(String constraintString) {
    return verifyVersion(VersionConstraint.parse(constraintString));
  }

  bool get supportsRemoteCallerIdSettings {
    // Remote caller ID settings support was added in 0.23.0-alpha.2
    return verifyVersionStr('>=0.23.0-alpha.2 <2.0.0');
  }

  bool get supportsRemoteFavorites {
    // Remote favorites support was added in 0.25.0-alpha.2
    return verifyVersionStr('>=0.25.0-alpha.2 <2.0.0');
  }

  bool get hybridPresenceAware {
    // Hybrid presence was was added in 0.28.0-alpha.1
    return verifyVersionStr('>=0.28.0-alpha.1 <2.0.0');
  }

  bool get supportsSessionTracking {
    // Listing and revoking the account's sessions was added in 0.35.0
    return verifyVersionStr('>=0.35.0-alpha <2.0.0');
  }

  bool get supportsPeerMessage {
    // peer_message app-to-app side channel was added in 0.33.0
    return verifyVersionStr('>=0.33.0-alpha <2.0.0');
  }

  bool get supportsConferenceRejoin {
    // conference_rejoin was added in 1.0.0. The 0.38.x line has conferencing
    // without it, and that is the only reason for this check.
    //
    // TODO(WT-2084): remove this check, and
    // CallCapabilitiesConfig.isConferenceRejoinEnabled with it, once the oldest
    // core the app accepts (WEBTRIT_APP_CORE_VERSION_CONSTRAINT) is 1.0.0 - or
    // sooner, when no deployment is left on 0.38.x, the one line without it.
    return verifyVersionStr('>=1.0.0-alpha <2.0.0');
  }
}
