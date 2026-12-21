import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

// The stored status of a message the SMS provider carries: functions, so that
// any mapper of such messages, each a mixin, can take them. The database keeps
// the core's `failed`, which the app reads as SendingStatus.notDelivered.

SendingStatus sendingStatusFromDrift(SendingStatusEnum value) => switch (value) {
  SendingStatusEnum.waiting => SendingStatus.waiting,
  SendingStatusEnum.sent => SendingStatus.sent,
  SendingStatusEnum.delivered => SendingStatus.delivered,
  SendingStatusEnum.failed => SendingStatus.notDelivered,
};

SendingStatusEnum sendingStatusToDrift(SendingStatus value) => switch (value) {
  // Only a message the server has is stored, and it is past the outbox.
  SendingStatus.pending || SendingStatus.notSent => throw ArgumentError.value(value, 'value', 'not a stored status'),
  SendingStatus.waiting => SendingStatusEnum.waiting,
  SendingStatus.sent => SendingStatusEnum.sent,
  SendingStatus.delivered => SendingStatusEnum.delivered,
  SendingStatus.notDelivered => SendingStatusEnum.failed,
};
