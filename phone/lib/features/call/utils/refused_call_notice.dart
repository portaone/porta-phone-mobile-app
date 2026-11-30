import 'package:webtrit_phone/app/notifications/models/notification.dart';
import 'package:webtrit_phone/models/models.dart';

import '../models/active_call.dart';
import '../models/notification.dart';

/// What the user is told when the server refuses an outgoing call before it is answered.
///
/// The one place that decides it for the codes the call bloc does not name itself. The codes the
/// operator agreed to send per reason (`CallRejectCodesConfig`, the same codes set in PortaSIP's
/// `sip.response_code_overrides`) name the reason; any other refusal code gets the neutral
/// "unable to complete the call", so a call never ends silently on an unknown code. A hangup of an
/// incoming call or of a call already answered is not a refusal: nothing is said for it here.
///
/// It answers with the notification and leaves submitting it to the caller, so the rule can be
/// read and tested without a bloc.
class RefusedCallNotice {
  const RefusedCallNotice(this.codes);

  final CallRejectCodesConfig codes;

  /// The notification for the reason [code] stands for, or null when [code] is no failure (below
  /// 400, so a reason turned off with `0` never matches), none of the agreed codes, or [call] is
  /// not an outgoing call still waiting for an answer.
  MessageNotification? reasonOf(int? code, ActiveCall? call) {
    if (code == null || code < 400 || !_refusable(call)) return null;
    if (code == codes.paymentRequired) return CallPaymentRequiredNotification();
    if (code == codes.destinationNotCovered) return CallDestinationNotCoveredNotification();
    return null;
  }

  /// The neutral notification for a refusal code the app has no meaning for, or null when
  /// [code] is no failure (below 400) or [call] is not an outgoing call still waiting for an
  /// answer.
  MessageNotification? unknownOf(int? code, ActiveCall? call) {
    if (code == null || code < 400 || !_refusable(call)) return null;
    return CallUnableToCompleteNotification();
  }

  static bool _refusable(ActiveCall? call) => call != null && call.isOutgoing && !call.wasAccepted;
}
