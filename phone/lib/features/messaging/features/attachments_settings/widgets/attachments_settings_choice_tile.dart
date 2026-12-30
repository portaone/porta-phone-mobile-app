import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// Automation id of one option of a sheet: the row it belongs to and the
/// value it stands for, such as `attachmentsSettingsOptionWifiLimit25`.
String attachmentsSettingsOptionId(String row, int value) =>
    settingsOptionId(attachmentsSettingsOptionIdPrefix, '$row$value');

/// One setting of the attachments: its name and its value, a tap opening
/// the choice of the value in a sheet, in the manner of the settings that
/// open a sheet of periods (`SessionAutoTerminateTile`).
class AttachmentsSettingsChoiceTile extends StatelessWidget {
  const AttachmentsSettingsChoiceTile({
    super.key,
    required this.identifier,
    required this.row,
    required this.icon,
    required this.title,
    required this.options,
    required this.value,
    required this.label,
    required this.onChosen,
  });

  final String identifier;

  /// What the row sets, in camelCase, for the ids of its options.
  final String row;
  final IconData icon;
  final String title;
  final List<int> options;
  final int value;
  final String Function(int value) label;
  final ValueChanged<int> onChosen;

  @override
  Widget build(BuildContext context) {
    return SemanticAction(
      identifier: identifier,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(label(value)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _choose(context),
      ),
    );
  }

  Future<void> _choose(BuildContext context) async {
    final chosen = await context.showModalBottomSheet<int>(
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _AttachmentsSettingsChoiceSheet(row: row, title: title, options: options, value: value, label: label),
    );
    if (chosen != null && chosen != value) onChosen(chosen);
  }
}

/// The choice of one setting, the value in force ticked; a tap
/// closes the sheet with the value chosen.
class _AttachmentsSettingsChoiceSheet extends StatelessWidget {
  const _AttachmentsSettingsChoiceSheet({
    required this.row,
    required this.title,
    required this.options,
    required this.value,
    required this.label,
  });

  final String row;
  final String title;
  final List<int> options;
  final int value;
  final String Function(int value) label;

  @override
  Widget build(BuildContext context) {
    return SemanticId(
      identifier: attachmentsSettingsSheetId,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final option in options)
              _AttachmentsSettingsOption(row: row, value: option, label: label(option), selected: option == value),
          ],
        ),
      ),
    );
  }
}

class _AttachmentsSettingsOption extends StatelessWidget {
  const _AttachmentsSettingsOption({
    required this.row,
    required this.value,
    required this.label,
    required this.selected,
  });

  final String row;
  final int value;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return SemanticAction(
      identifier: attachmentsSettingsOptionId(row, value),
      child: ListTile(
        title: Text(label),
        selected: selected,
        trailing: selected ? const Icon(Icons.check) : null,
        onTap: () => Navigator.of(context).pop(value),
      ),
    );
  }
}
