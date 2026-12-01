import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'diagnostic_push_delivery_details.dart';

/// Push delivery as a row of the Diagnostic screen: what the check concluded
/// for the current network, and a mark. A tap opens the sheet with the steps
/// and the button that runs them - the way every row of that screen works.
///
/// Renders nothing where the check is not supported.
class DiagnosticPushDeliveryItem extends StatelessWidget {
  const DiagnosticPushDeliveryItem({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PushDeliveryCubit, PushDeliveryState>(
      builder: (context, state) {
        if (!state.supported) return const SizedBox.shrink();

        final summary = PushDeliverySummary.of(state);
        final color = summary.color(context);
        final mark = switch (summary.level) {
          PushDeliveryLevel.running => const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          PushDeliveryLevel.delivered => Icon(Icons.check_circle, color: color),
          PushDeliveryLevel.notDelivered => Icon(Icons.error_outline, color: color),
          PushDeliveryLevel.unknown || PushDeliveryLevel.offline => Icon(Icons.help_outline, color: color),
        };

        return SemanticAction(
          identifier: settingsOptionId(pushDeliveryRowIdPrefix, summary.name),
          child: ListTile(
            title: Text(context.l10n.sessionIssue_pushDelivery_title),
            subtitle: Text(summary.line(context.l10n), style: summary.warns ? TextStyle(color: color) : null),
            trailing: mark,
            onTap: () => _showDetails(context),
          ),
        );
      },
    );
  }

  void _showDetails(BuildContext context) {
    final cubit = context.read<PushDeliveryCubit>();

    context.showModalBottomSheet<void>(
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BlocProvider.value(
        value: cubit,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(title: Text(sheetContext.l10n.sessionIssue_pushDelivery_title)),
                const DiagnosticPushDeliveryDetails(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the push delivery check stands on the current network.
enum PushDeliveryLevel { unknown, running, offline, delivered, notDelivered }

/// The push delivery check read into what is shown of it: where it stands,
/// whether that is a warning, and the words and colours for it - so the row of
/// the Diagnostic screen and the sheet it opens always say the same.
class PushDeliverySummary {
  const PushDeliverySummary({required this.level, required this.warns});

  factory PushDeliverySummary.of(PushDeliveryState state) {
    final level = switch (state) {
      PushDeliveryState(running: true) => PushDeliveryLevel.running,
      PushDeliveryState(offline: true) => PushDeliveryLevel.offline,
      PushDeliveryState(verdict: PushDeliveryVerdict.delivered) => PushDeliveryLevel.delivered,
      PushDeliveryState(verdict: PushDeliveryVerdict.notDelivered) => PushDeliveryLevel.notDelivered,
      _ => PushDeliveryLevel.unknown,
    };
    return PushDeliverySummary(
      level: level,
      // Under the persistent connection a blocked push harms nobody, so it is said, not warned of.
      warns: level == PushDeliveryLevel.notDelivered && state.pushMode,
    );
  }

  final PushDeliveryLevel level;

  /// Whether pushes not arriving matters: they are how incoming calls arrive.
  final bool warns;

  /// The part of an identifier that names the level.
  String get name => level.name;

  /// The level in a line, for the row.
  String line(AppLocalizations l10n) => switch (level) {
    PushDeliveryLevel.notDelivered => l10n.sessionIssue_pushDelivery_caption,
    _ => details(l10n),
  };

  /// The level in full, for the sheet.
  String details(AppLocalizations l10n) => switch (level) {
    PushDeliveryLevel.unknown => l10n.pushDelivery_verdict_unknown,
    PushDeliveryLevel.running => l10n.pushDelivery_verdict_running,
    PushDeliveryLevel.offline => l10n.pushDelivery_verdict_offline,
    PushDeliveryLevel.delivered => l10n.pushDelivery_verdict_delivered,
    PushDeliveryLevel.notDelivered => l10n.pushDelivery_verdict_notDelivered,
  };

  /// The colour that says how the level stands: of the mark, and of the words
  /// where they are coloured.
  Color color(BuildContext context) => switch (level) {
    PushDeliveryLevel.delivered => Theme.of(context).statusOk,
    PushDeliveryLevel.notDelivered when warns => Theme.of(context).statusWarning,
    _ => Theme.of(context).statusNeutral,
  };

  @override
  bool operator ==(Object other) => other is PushDeliverySummary && other.level == level && other.warns == warns;

  @override
  int get hashCode => Object.hash(level, warns);
}
