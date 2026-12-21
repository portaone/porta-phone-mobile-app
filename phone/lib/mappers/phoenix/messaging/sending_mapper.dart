import 'package:webtrit_phone/models/models.dart';

/// The core's `sending_status` of an SMS, a group message or a recipient; one
/// this app does not know yet is read as sent rather than failing the page.
SendingStatus sendingStatusFromWire(Object? value) => switch (value) {
  'waiting' => SendingStatus.waiting,
  'delivered' => SendingStatus.delivered,
  'failed' => SendingStatus.notDelivered,
  _ => SendingStatus.sent,
};

/// The core's `sending_failure`; null for none and for one this app does not
/// know yet, shown as a plain "not delivered".
DeliveryFailure? sendingFailureFromWire(Object? value) {
  final reason = switch (value) {
    'cannot_receive' => DeliveryFailureReason.cannotReceive,
    'opted_out' => DeliveryFailureReason.optedOut,
    'blocked' => DeliveryFailureReason.blocked,
    'sender_not_allowed' => DeliveryFailureReason.senderNotAllowed,
    _ => null,
  };
  return reason == null ? null : DeliveryFailure(reason);
}
