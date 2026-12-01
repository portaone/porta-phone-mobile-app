import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/app/notifications/models/notification.dart';

import '../models/notification.dart';

/// What the user is told when the server ends a call with a response code.
///
/// The one place that decides it, so the rule can be read and tested without a bloc. It answers
/// with the notification and leaves submitting it to the caller.
class HangupNotice {
  const HangupNotice();

  /// The notification for a hangup that carried [code], or null when nothing is said: the code
  /// is not one the app knows, or it is an ordinary end of a call (declined, cancelled, cleared).
  MessageNotification? of(int code) {
    final known = SignalingResponseCode.values.byCode(code);
    return switch (known) {
      null => null,
      SignalingResponseCode.declineCall => null,
      SignalingResponseCode.normalUnspecified => null,
      SignalingResponseCode.requestTerminated => null,
      // A 403 on an outgoing call is the switch refusing this one call (destination not in the
      // tariff, no funds, a blocked number); the response carries no reason to tell them apart,
      // and other numbers may still be callable, so the message stays neutral.
      SignalingResponseCode.unauthorizedRequest => CallUnableToCompleteNotification(),
      SignalingResponseCode.rejected => CallRejectedNotification(),
      SignalingResponseCode.unwanted => CallUnwantedNotification(),
      SignalingResponseCode.userNotExist => CallUserNotExistNotification(),
      SignalingResponseCode.busyEverywhere || SignalingResponseCode.userBusy => CallBusyNotification(),
      SignalingResponseCode.invalidNumberFormat => CallInvalidNumberNotification(),
      _ => CallUnableToCompleteNotification(),
    };
  }

  /// Whether [code] is one the app knows by name yet has no message of its own for, so the
  /// neutral message stands in. Such a hangup is worth a report: it tells which code to give a
  /// message next.
  bool lacksOwnMessage(int code) {
    final known = SignalingResponseCode.values.byCode(code);
    return switch (known) {
      null => false,
      SignalingResponseCode.declineCall ||
      SignalingResponseCode.normalUnspecified ||
      SignalingResponseCode.requestTerminated ||
      SignalingResponseCode.unauthorizedRequest ||
      SignalingResponseCode.rejected ||
      SignalingResponseCode.unwanted ||
      SignalingResponseCode.userNotExist ||
      SignalingResponseCode.busyEverywhere ||
      SignalingResponseCode.userBusy ||
      SignalingResponseCode.invalidNumberFormat => false,
      _ => true,
    };
  }
}
