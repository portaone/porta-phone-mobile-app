import 'package:material_ui/material_ui.dart';

import 'package:permission_handler/permission_handler.dart';

import 'package:webtrit_phone/extensions/status_colors.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

extension PermissionStatusL10n on PermissionStatus {
  String title(BuildContext context) {
    switch (this) {
      case PermissionStatus.denied:
        return context.l10n.diagnostic_permissionStatus_denied;
      case PermissionStatus.granted:
        return context.l10n.diagnostic_permissionStatus_granted;
      case PermissionStatus.restricted:
        return context.l10n.diagnostic_permissionStatus_restricted;
      case PermissionStatus.limited:
        return context.l10n.diagnostic_permissionStatus_limited;
      case PermissionStatus.permanentlyDenied:
        return context.l10n.diagnostic_permissionStatus_permanentlyDenied;
      case PermissionStatus.provisional:
        return context.l10n.diagnostic_permissionStatus_provisional;
    }
  }

  Color color(BuildContext context) {
    final theme = Theme.of(context);
    switch (this) {
      case PermissionStatus.denied:
      case PermissionStatus.permanentlyDenied:
        return theme.statusError;
      case PermissionStatus.granted:
        return theme.statusOk;
      case PermissionStatus.restricted:
      case PermissionStatus.limited:
      case PermissionStatus.provisional:
        return theme.statusWarning;
    }
  }
}
