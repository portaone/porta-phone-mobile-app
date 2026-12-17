import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/l10n/l10n.dart';

import 'package:webtrit_phone/models/models.dart';

extension IncomingCallTypeL10n on IncomingCallType {
  String titleL10n(BuildContext context) {
    return switch (this) {
      IncomingCallType.pushNotification => context.l10n.settings_network_incomingCallType_pushNotification_title,
      IncomingCallType.socket => context.l10n.settings_network_incomingCallType_socket_title,
    };
  }

  /// One short line for the list; [descriptionL10n] is the full text of the type's screen.
  String summaryL10n(BuildContext context) {
    return switch (this) {
      IncomingCallType.pushNotification => context.l10n.settings_network_incomingCallType_pushNotification_summary,
      IncomingCallType.socket => context.l10n.settings_network_incomingCallType_socket_summary,
    };
  }

  String descriptionL10n(BuildContext context) {
    return switch (this) {
      IncomingCallType.pushNotification => context.l10n.settings_network_incomingCallType_pushNotification_description,
      IncomingCallType.socket => context.l10n.settings_network_incomingCallType_socket_description,
    };
  }

  String? remainderTitleL10n(BuildContext context) {
    return switch (this) {
      IncomingCallType.pushNotification => null,
      IncomingCallType.socket => context.l10n.persistentConnectionReminderTitle,
    };
  }

  String? remainderDescriptionL10n(BuildContext context) {
    return switch (this) {
      IncomingCallType.pushNotification => null,
      IncomingCallType.socket => context.l10n.settings_network_incomingCallType_socket_reminder,
    };
  }
}
