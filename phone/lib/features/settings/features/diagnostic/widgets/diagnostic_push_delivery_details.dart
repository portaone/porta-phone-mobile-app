import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'diagnostic_push_delivery_item.dart';

/// The push delivery diagnosis as the content of its details sheet: the verdict
/// for the current network, one row per step, the button that runs every step,
/// and - while it warns - the button that closes the warning.
///
/// Every row is there from the start, so a run only changes marks and words and
/// nothing moves. A failed step says what that means in its own row.
///
/// Renders nothing where the diagnosis is not supported. Changing how incoming
/// calls arrive is not offered here: that is the Network settings.
class DiagnosticPushDeliveryDetails extends StatelessWidget {
  const DiagnosticPushDeliveryDetails({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PushDeliveryCubit, PushDeliveryState>(
      builder: (context, state) {
        if (!state.supported) return const SizedBox.shrink();

        final summary = PushDeliverySummary.of(state);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 24, 4),
              child: Semantics(
                identifier: settingsOptionId(pushDeliveryVerdictIdPrefix, summary.name),
                child: Text(
                  summary.details(context.l10n),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: summary.color(context)),
                ),
              ),
            ),
            for (final step in PushDeliveryStep.values) _StepTile(step: step, status: state.statusOf(step)),
            // One full-width button per line: side by side they wrapped at different widths.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  SemanticAction(
                    identifier: pushDeliveryCheckButtonId,
                    child: OutlinedButton(
                      onPressed: state.running ? null : context.read<PushDeliveryCubit>().runManualCheck,
                      child: Text(context.l10n.pushDelivery_action_check),
                    ),
                  ),
                  // Closing the warning is offered only while it is shown.
                  if (state.warns && !state.running)
                    SemanticAction(
                      identifier: pushDeliveryDismissButtonId,
                      child: TextButton(
                        onPressed: context.read<PushDeliveryCubit>().dismissWarning,
                        child: Text(context.l10n.pushDelivery_action_dismiss),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.step, required this.status});

  final PushDeliveryStep step;
  final PushDeliveryStepStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    final title = switch (step) {
      PushDeliveryStep.pushService => l10n.pushDelivery_step_pushService,
      PushDeliveryStep.pushToken => l10n.pushDelivery_step_pushToken,
      PushDeliveryStep.deliveryChannel => l10n.pushDelivery_step_deliveryChannel,
      PushDeliveryStep.testPush => l10n.pushDelivery_step_testPush,
    };
    final (Widget mark, String word) = switch (status) {
      PushDeliveryStepStatus.pending => (Icon(Icons.remove, color: muted), l10n.pushDelivery_stepStatus_pending),
      PushDeliveryStepStatus.running => (
        const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        l10n.pushDelivery_stepStatus_running,
      ),
      PushDeliveryStepStatus.passed => (
        Icon(Icons.check_circle, color: Theme.of(context).statusOk),
        l10n.pushDelivery_stepStatus_passed,
      ),
      PushDeliveryStepStatus.failed => (
        Icon(Icons.error_outline, color: Theme.of(context).statusError),
        l10n.pushDelivery_stepStatus_failed,
      ),
      PushDeliveryStepStatus.skipped => (
        Icon(Icons.do_not_disturb_on_outlined, color: muted),
        l10n.pushDelivery_stepStatus_skipped,
      ),
    };

    // What this outcome means, where the word alone does not say it.
    final outcome = switch ((step, status)) {
      (PushDeliveryStep.pushService, PushDeliveryStepStatus.failed) => l10n.pushDelivery_step_pushService_failed,
      (PushDeliveryStep.pushToken, PushDeliveryStepStatus.failed) => l10n.pushDelivery_step_pushToken_failed,
      (PushDeliveryStep.deliveryChannel, PushDeliveryStepStatus.failed) =>
        l10n.pushDelivery_step_deliveryChannel_failed,
      (PushDeliveryStep.testPush, PushDeliveryStepStatus.failed) => l10n.pushDelivery_step_testPush_failed,
      (PushDeliveryStep.testPush, PushDeliveryStepStatus.skipped) => l10n.pushDelivery_step_testPush_skipped,
      _ => null,
    };

    // The row says what went wrong itself, so nothing has to be opened to read it.
    return Semantics(
      identifier: settingsOptionId(settingsOptionId(pushDeliveryStepIdPrefix, step.name), status.name),
      child: ListTile(
        dense: true,
        leading: SizedBox.square(dimension: 24, child: Center(child: mark)),
        title: Text(title),
        subtitle: Text(outcome ?? word),
      ),
    );
  }
}
