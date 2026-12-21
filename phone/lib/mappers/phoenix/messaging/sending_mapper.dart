import 'package:webtrit_phone/models/models.dart';

/// The core's `sending_status` of an SMS; one this app does not know yet is
/// read as sent rather than failing the page.
SendingStatus sendingStatusFromWire(Object? value) => switch (value) {
  'waiting' => SendingStatus.waiting,
  'delivered' => SendingStatus.delivered,
  'failed' => SendingStatus.notDelivered,
  _ => SendingStatus.sent,
};
