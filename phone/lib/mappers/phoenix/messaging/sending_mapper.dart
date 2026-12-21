import 'package:webtrit_phone/models/models.dart';

/// The core's `sending_status` of an SMS; one this app does not know yet is
/// read as sent rather than failing the page.
SmsSendingStatus sendingStatusFromWire(Object? value) => switch (value) {
  'waiting' => SmsSendingStatus.waiting,
  'delivered' => SmsSendingStatus.delivered,
  'failed' => SmsSendingStatus.failed,
  _ => SmsSendingStatus.sent,
};
