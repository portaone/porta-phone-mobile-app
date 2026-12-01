import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/app/notifications/models/notification.dart';

import '../models/active_call.dart';
import '../models/call_refusal_cause.dart';
import '../models/notification.dart';

/// What the user is told when the server ends a call with a response code.
///
/// The one place that decides it, so the rule can be read and tested without a bloc. It answers
/// with the notification and leaves submitting it to the caller.
///
/// For an outgoing call ended before it is answered - a refused call - the decision goes in this
/// order: the cause the server named, then the app's own meaning of the code, then the neutral
/// message for any other failure code, so a refused call never ends silently.
class HangupNotice {
  const HangupNotice();

  /// The notification for a hangup of [call] that carried [code] and, when the server named
  /// one, [cause]; null when nothing is said.
  ///
  /// [cause] counts only for a refused call: the same hangup ending an incoming call or a call
  /// already answered is not a refusal, and the server names causes without looking at that.
  MessageNotification? of(int code, {CallRefusalCause? cause, ActiveCall? call}) {
    final refused = call != null && call.isOutgoing && !call.wasAccepted;
    if (refused && cause != null) {
      return switch (cause) {
        CallRefusalCause.paymentRequired => CallPaymentRequiredNotification(),
        CallRefusalCause.destinationNotCovered => CallDestinationNotCoveredNotification(),
      };
    }

    final known = SignalingResponseCode.values.byCode(code);
    return switch (known) {
      // A failure code the app has no meaning for still ended the user's call attempt.
      null => refused && code >= 400 ? CallUnableToCompleteNotification() : null,
      SignalingResponseCode.declineCall => null,
      SignalingResponseCode.normalUnspecified => null,
      SignalingResponseCode.requestTerminated => null,
      // A 403 on an outgoing call is the switch refusing this one call (destination not in the
      // tariff, no funds, a blocked number); without a named cause there is nothing to tell them
      // apart, and other numbers may still be callable, so the message stays neutral.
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
