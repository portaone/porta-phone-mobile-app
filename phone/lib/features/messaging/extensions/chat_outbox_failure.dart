import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

extension ChatOutboxFailureL10n on ChatOutboxFailure {
  /// What the user is told about the send under the message it belongs to.
  String nameL10n(BuildContext context) {
    return switch (this) {
      ChatOutboxMessageFailure() => context.l10n.messaging_MessageView_notSent,
      ChatOutboxEditFailure() => context.l10n.messaging_MessageView_editNotSent,
      ChatOutboxDeleteFailure() => context.l10n.messaging_MessageView_deleteNotSent,
    };
  }
}

extension SmsOutboxFailureL10n on SmsOutboxFailure {
  /// What the user is told about the send under the message it belongs to.
  String nameL10n(BuildContext context) {
    return switch (this) {
      SmsOutboxMessageFailure() => context.l10n.messaging_MessageView_notSent,
      SmsOutboxDeleteFailure() => context.l10n.messaging_MessageView_deleteNotSent,
    };
  }
}
