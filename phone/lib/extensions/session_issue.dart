import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/extensions/status_colors.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

extension SessionIssueSeverityColor on SessionIssueSeverity {
  /// From the theme, the same colours every status on screen is said in.
  Color color(BuildContext context) {
    final theme = Theme.of(context);
    switch (this) {
      case SessionIssueSeverity.critical:
        return theme.statusError;
      case SessionIssueSeverity.warning:
        return theme.statusWarning;
      case SessionIssueSeverity.info:
        return theme.statusInfo;
    }
  }
}

extension SessionIssueL10n on SessionIssue {
  /// Short title shown where a single line is available (e.g. account row title).
  String title(BuildContext context) {
    switch (id) {
      case SessionIssueId.microphoneUnavailable:
        return context.l10n.diagnostic_permission_microphone_title;
      case SessionIssueId.limitedStandaloneCallMode:
        // Same warning as the diagnostic calling-mode row - reuse its strings.
        return context.l10n.diagnostic_callingMode_standalone_title;
      case SessionIssueId.fullScreenCallsUnavailable:
        return context.l10n.diagnostic_fullScreenIntent_tile_title;
      case SessionIssueId.pushDeliveryUnavailable:
        return context.l10n.sessionIssue_pushDelivery_title;
    }
  }

  /// One-line caption summarizing the issue (e.g. account row subtitle).
  String caption(BuildContext context) {
    switch (id) {
      case SessionIssueId.microphoneUnavailable:
        return context.l10n.settings_missingMicrophoneIndicator_title;
      case SessionIssueId.limitedStandaloneCallMode:
        return context.l10n.diagnostic_callingMode_standalone_caption;
      case SessionIssueId.fullScreenCallsUnavailable:
        return context.l10n.diagnostic_fullScreenIntent_caption;
      case SessionIssueId.pushDeliveryUnavailable:
        return context.l10n.sessionIssue_pushDelivery_caption;
    }
  }

  Color color(BuildContext context) => severity.color(context);
}
