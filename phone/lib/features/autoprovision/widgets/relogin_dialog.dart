import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class ReloginDialog extends StatelessWidget {
  const ReloginDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.autoprovision_ReloginDialog_title),
      content: Text(context.l10n.autoprovision_ReloginDialog_text),
      actions: <Widget>[
        SemanticAction(
          identifier: autoprovisionReloginConfirmButtonId,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.autoprovision_ReloginDialog_confirm),
          ),
        ),
        SemanticAction(
          identifier: autoprovisionReloginDeclineButtonId,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.autoprovision_ReloginDialog_decline),
          ),
        ),
      ],
    );
  }
}
