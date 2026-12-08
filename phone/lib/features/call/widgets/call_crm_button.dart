import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// The toolbar button that opens the caller's record in the brand's CRM page.
///
/// It only presents: whether it is there and what the press opens are
/// decided by the screen (CallActiveScaffold), which knows the call.
class CallCrmButton extends StatelessWidget {
  const CallCrmButton({super.key, required this.config, required this.onPressed});

  final CrmButtonConfig config;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // The brand's own name for the button, a key or plain text, is what the
    // person sees on the page it opens, so it is also what the button is called.
    // No fallback to parseL10n: it would replace a title written as plain
    // text, which is no key, with the app's wording.
    final title = config.titleL10n;
    final label = title == null ? context.l10n.call_SemanticsLabel_openCrm : context.parseL10n(title);
    return SemanticAction(
      label: label,
      identifier: callActionsCrmId,
      child: IconButton(
        key: callActionsCrmKey,
        icon: Icon(config.icon ?? Icons.contact_page_outlined),
        onPressed: onPressed,
      ),
    );
  }
}
