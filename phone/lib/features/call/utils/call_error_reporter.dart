import 'package:logging/logging.dart';

import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/utils/crashlytics_utils.dart';
import 'package:webtrit_phone/app/notifications/models/notification.dart';

import '../models/call_hangup.dart';
import '../models/call_refusal_cause.dart';
import '../models/notification.dart';
import 'user_media_builder.dart';

final _logger = Logger('CallBloc:SignalingErrorReporter');

/// Interface for reporting errors that occur during call processing.
///
/// This abstraction allows injecting different error reporting strategies,
/// such as production or mock implementations.
abstract interface class CallErrorReporter {
  /// Handles an error that occurred during the call lifecycle.
  ///
  /// The [error] is the caught exception or object.
  /// The [stack] is the optional stack trace associated with the error.
  /// The [context] describes where or why the error occurred — useful for logging.
  void handle(Object error, StackTrace? stack, String context);
}

/// Default implementation of [CallErrorReporter] for handling and reporting
/// call-related and signaling-related errors.
///
/// This class logs every error, determines whether to notify the user,
/// and sends the appropriate [Notification] via the injected [submitNotification] function.
class DefaultCallErrorReporter implements CallErrorReporter {
  /// Creates a new instance of [DefaultCallErrorReporter].
  ///
  /// Requires a [submitNotification] callback that handles user notifications.
  const DefaultCallErrorReporter(this.submitNotification);

  /// A function used to dispatch user-facing notifications.
  final void Function(Notification) submitNotification;

  @override
  void handle(Object error, StackTrace? stack, String context, {bool recordError = true}) {
    if (error is CallHangup) {
      _handleHangup(error);
      return;
    }
    // TODO: implement signaling request response mechanism and handle request specific result instead of catching global errors
    // In such case it will be just result of OutgoingCallRequest
    if (error is SignalingErrorException && error.code == 503 && error.reason.contains('busy line')) {
      submitNotification(const CallServiceBusyLineNotification());
      return;
    }
    if (error is UserMediaTrackSetupError) {
      _logger.warning('[$context] MediaStreamAddTrack failed (stale track): $error', error, stack);
      submitNotification(const CallMediaTrackSetupErrorNotification());
      return;
    }
    if (error is UserMediaError) {
      submitNotification(const CallUserMediaErrorNotification());
      return;
    }

    _logger.severe('[$context] An error occurred: $error', error, stack);
    if (recordError) {
      // Record the error in Crashlytics or any other error tracking service
      CrashlyticsUtils.recordError(error, stack: stack, reason: 'CallErrorReporter: $context');
    }
  }

  /// Tells the user why the server ended a call, when that is worth telling.
  ///
  /// A hangup the server marks service unreachable comes first, whatever its code or cause: the
  /// phone service never took the call, and the user is told so unless they had hung up already.
  /// For an outgoing call ended before it is answered - a refused call - the decision then goes in
  /// this order: the cause the server named, then the app's own meaning of the code, then the
  /// neutral message for any other failure code, so a refused call never ends silently. The server names
  /// causes without looking at the call: the same hangup ending an incoming call or a call already
  /// answered is not a refusal and gets no cause message.
  void _handleHangup(CallHangup hangup) {
    final CallHangup(:callId, :code, :reason, :cause, :serviceUnreachable, :call) = hangup;
    // The server says the phone service never took the call; the code is its own SIP stack's.
    // A call the user already hung up ends silently: its SIP transaction can outlive it by
    // up to half a minute, and the message would then appear over whatever is on screen.
    if (serviceUnreachable) {
      if (call != null && call.hungUpTime == null) submitNotification(CallServiceUnavailableNotification());
      return;
    }

    final refused = call != null && call.isOutgoing && !call.wasAccepted;
    if (refused && cause != null) {
      submitNotification(switch (cause) {
        CallRefusalCause.paymentRequired => CallPaymentRequiredNotification(),
        CallRefusalCause.destinationNotCovered => CallDestinationNotCoveredNotification(),
      });
      return;
    }

    final known = SignalingResponseCode.values.byCode(code);
    switch (known) {
      case null:
        // A failure code the app has no meaning for still ended the user's call attempt.
        if (refused && code >= 400) submitNotification(CallUnableToCompleteNotification());
      case SignalingResponseCode.declineCall:
        break;
      case SignalingResponseCode.normalUnspecified:
        break;
      case SignalingResponseCode.requestTerminated:
        break;
      case SignalingResponseCode.unauthorizedRequest:
        // A 403 on an outgoing call is the switch refusing this one call (destination not in the
        // tariff, no funds, a blocked number); without a named cause there is nothing to tell them
        // apart, and other numbers may still be callable, so the message stays neutral.
        submitNotification(CallUnableToCompleteNotification());
      case SignalingResponseCode.rejected:
        submitNotification(CallRejectedNotification());
      case SignalingResponseCode.unwanted:
        submitNotification(CallUnwantedNotification());
      case SignalingResponseCode.userNotExist:
        submitNotification(CallUserNotExistNotification());
      case SignalingResponseCode.busyEverywhere || SignalingResponseCode.userBusy:
        submitNotification(CallBusyNotification());
      case SignalingResponseCode.invalidNumberFormat:
        submitNotification(CallInvalidNumberNotification());
      default:
        // A code the app knows by name yet has no message of its own for: the neutral message
        // stands in, and the report tells which code to give a message next.
        submitNotification(CallUnableToCompleteNotification());
        _logger.severe('onCallSignalingEventHangup: $known');
        CrashlyticsUtils.recordError(
          'CallBloc - onCallSignalingEventHangup ${known.name}',
          information: [
            'callId: $callId',
            'reason: $reason',
            if (call != null) 'callDirection: ${call.direction.name}',
            if (call != null) 'callStatus: ${call.processingStatus.name}',
          ],
        );
    }
  }
}
