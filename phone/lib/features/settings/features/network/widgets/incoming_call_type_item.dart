import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// One incoming call type in the list of the Network settings: its name, and
/// under it whether it is the one in use and a short line about it. The arrow
/// says the item opens - [onTap] leads to the screen of that type, where it is
/// described in full and turned on. A tap here never switches the type.
///
/// [warns] puts a warning sign right after the name (something is wrong with
/// this type on the current network); what exactly is said on its screen. The
/// item keeps its height either way.
///
/// [identifier] names the item for UI tests; [warningIdentifier] wraps it while
/// the sign shows, so a test can tell the warning is there without reading it.
class IncomingCallTypeItem extends StatelessWidget {
  const IncomingCallTypeItem({
    super.key,
    required this.title,
    required this.summary,
    required this.inUse,
    required this.onTap,
    this.warns = false,
    this.identifier,
    this.warningIdentifier,
  });

  final String title;
  final String summary;
  final bool inUse;
  final bool warns;
  final VoidCallback onTap;
  final String? identifier;
  final String? warningIdentifier;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warningIdentifier = this.warningIdentifier;

    final Widget item = SemanticAction(
      identifier: identifier,
      child: ListTile(
        onTap: onTap,
        title: Text.rich(
          TextSpan(
            text: title,
            children: [
              if (warns)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Icon(Icons.warning_amber_rounded, size: 20, color: Theme.of(context).statusWarning),
                  ),
                ),
            ],
          ),
        ),
        subtitle: Text.rich(
          TextSpan(
            children: [
              if (inUse) ...[
                TextSpan(
                  text: context.l10n.settings_network_incomingCallType_active,
                  style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
                ),
                const TextSpan(text: ' \u00b7 '),
              ],
              TextSpan(text: summary),
            ],
          ),
        ),
        trailing: Icon(Icons.keyboard_arrow_right, color: theme.colorScheme.onSurfaceVariant),
      ),
    );

    if (!warns || warningIdentifier == null) return item;
    return Semantics(container: true, explicitChildNodes: true, identifier: warningIdentifier, child: item);
  }
}
