import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/messaging/sending.dart';

extension SendingStatusL10n on SendingStatus {
  String nameL10n(BuildContext context) {
    switch (this) {
      // A pending message shows a spinner, not this word.
      case SendingStatus.pending:
        return context.l10n.messaging_SmsSendingStatus_waiting;
      case SendingStatus.notSent:
        return context.l10n.messaging_MessageView_notSent;
      case SendingStatus.waiting:
        return context.l10n.messaging_SmsSendingStatus_waiting;
      case SendingStatus.sent:
        return context.l10n.messaging_SmsSendingStatus_sent;
      case SendingStatus.notDelivered:
        return context.l10n.messaging_SmsSendingStatus_failed;
      case SendingStatus.delivered:
        return context.l10n.messaging_SmsSendingStatus_delivered;
    }
  }
}
