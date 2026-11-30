import 'package:material_ui/material_ui.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'watch_section.dart';

/// The one chip of a list section on a watch ([WatchSection]): a full-width
/// pill naming the option shown, under the section's title; a tap shows the
/// next option, the first after the last. Every list section with a choice -
/// voicemail filters, recents filters, address books, chats and SMS - heads
/// its list with this, so the control sits and behaves the same everywhere.
///
/// The section says what an option is called and drawn as; [semanticsLabel]
/// is what a screen reader hears for the label shown, the chip's own name
/// with it ("Filter, currently Saved").
class WatchSectionChip<T> extends StatelessWidget {
  const WatchSectionChip({
    super.key,
    required this.section,
    required this.label,
    required this.icon,
    required this.semanticsLabel,
    this.buttonKey,
    this.identifier,
  });

  final WatchSection<T> section;

  /// What an option is called on the pill.
  final String Function(T option) label;

  /// The mark beside the name for an option.
  final IconData Function(T option) icon;

  /// What a screen reader hears, given the label shown.
  final String Function(String label) semanticsLabel;

  /// The phone's key and automation id of the chooser this stands in for.
  final Key? buttonKey;
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final selected = section.selected;
    final shown = label(selected);
    return WatchPillButton(
      buttonKey: buttonKey,
      identifier: identifier,
      icon: icon(selected),
      label: shown,
      semanticsLabel: semanticsLabel(shown),
      onPressed: () => section.onSelected(section.next),
    );
  }
}
