import 'package:material_ui/material_ui.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/extensions/status_colors.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

extension SpecialPermissionStatusL10n on CallkeepSpecialPermissionStatus {
  String title(BuildContext context) {
    switch (this) {
      case CallkeepSpecialPermissionStatus.granted:
        return context.l10n.diagnostic_specialPermissionStatus_granted;
      case CallkeepSpecialPermissionStatus.denied:
        return context.l10n.diagnostic_specialPermissionStatus_denied;
      case CallkeepSpecialPermissionStatus.unknown:
        return context.l10n.diagnostic_specialPermissionStatus_unknown;
    }
  }

  Color color(BuildContext context) {
    final theme = Theme.of(context);
    switch (this) {
      case CallkeepSpecialPermissionStatus.granted:
        return theme.statusOk;
      case CallkeepSpecialPermissionStatus.denied:
        return theme.statusError;
      case CallkeepSpecialPermissionStatus.unknown:
        return theme.statusWarning;
    }
  }
}
