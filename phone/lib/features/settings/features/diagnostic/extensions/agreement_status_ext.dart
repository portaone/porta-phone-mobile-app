import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/extensions/status_colors.dart';
import 'package:webtrit_phone/models/models.dart';

extension AgreementStatusExt on AgreementStatus {
  Color color(BuildContext context) {
    final theme = Theme.of(context);
    switch (this) {
      case AgreementStatus.accepted:
        return theme.statusOk;
      case AgreementStatus.declined:
        return theme.statusError;
      case AgreementStatus.pending:
        return theme.statusWarning;
    }
  }

  IconData get icon {
    switch (this) {
      case AgreementStatus.accepted:
        return Icons.check_circle;
      case AgreementStatus.declined:
        return Icons.error_outline;
      case AgreementStatus.pending:
        return Icons.pending;
    }
  }
}
