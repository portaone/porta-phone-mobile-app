import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../bloc/network_cubit.dart';
import '../extensions/extensions.dart';

/// The screen of one incoming call type, opened from its item in the Network
/// settings: what the type does in full, whether it is the one in use, and -
/// for a type that is not - the button that turns it on.
///
/// The push type also says when pushes do not reach the phone on the current
/// network and leads to the check ([onOpenDiagnostic]); the check itself lives
/// on the Diagnostic screen.
///
/// Reads [NetworkCubit] and [PushDeliveryCubit] from the context; what follows
/// a switch (the reminder, the battery warning) is the Network screen's.
class IncomingCallTypeScreen extends StatelessWidget {
  const IncomingCallTypeScreen({super.key, required this.type, required this.onOpenDiagnostic});

  final IncomingCallType type;
  final VoidCallback onOpenDiagnostic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final typeName = type.name;

    return SemanticId(
      identifier: settingsOptionId(settingsIncomingCallTypeScreenIdPrefix, typeName),
      child: Scaffold(
        // Pushed over the Network screen, not a route of the router: the bar's own back button.
        appBar: AppBar(title: Text(type.titleL10n(context))),
        body: BlocBuilder<NetworkCubit, NetworkState>(
          builder: (context, state) {
            final model = state.incomingCallTypeModels.firstWhereOrNull((model) => model.incomingCallType == type);
            final inUse = model?.selected ?? false;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(type.descriptionL10n(context), style: theme.textTheme.bodyMedium),
                        _Label(l10n.settings_network_incomingCallType_status),
                        Semantics(
                          identifier: settingsOptionId(
                            settingsIncomingCallTypeStatusIdPrefix,
                            inUse ? 'active' : 'inactive',
                          ),
                          child: Text(
                            inUse
                                ? l10n.settings_network_incomingCallType_active
                                : l10n.settings_network_incomingCallType_inactive,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: inUse ? theme.colorScheme.primary : null,
                            ),
                          ),
                        ),
                        if (type == IncomingCallType.pushNotification) _PushWarning(onOpenDiagnostic: onOpenDiagnostic),
                      ],
                    ),
                  ),
                ),
                if (model != null && !inUse)
                  SafeArea(
                    top: false,
                    minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: SemanticAction(
                      identifier: settingsOptionId(settingsIncomingCallTypeOptionIdPrefix, typeName),
                      child: FilledButton(
                        onPressed: () => context.read<NetworkCubit>().selectIncomingCallType(model),
                        child: Text(l10n.settings_network_incomingCallType_activate),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 4),
      child: Text(text, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    );
  }
}

/// While pushes are not delivered on the current network: says so and leads to
/// the check. Renders nothing otherwise.
class _PushWarning extends StatelessWidget {
  const _PushWarning({required this.onOpenDiagnostic});

  final VoidCallback onOpenDiagnostic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return BlocSelector<PushDeliveryCubit, PushDeliveryState, bool>(
      selector: (delivery) => delivery.warns,
      builder: (context, warns) {
        if (!warns) return const SizedBox.shrink();

        return Semantics(
          container: true,
          explicitChildNodes: true,
          identifier: settingsIncomingCallTypePushWarningId,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Label(l10n.settings_network_incomingCallType_onThisNetwork),
              Text(
                l10n.sessionIssue_pushDelivery_caption,
                style: theme.textTheme.titleMedium?.copyWith(color: Theme.of(context).statusWarning),
              ),
              SemanticAction(
                identifier: pushDeliveryOpenDiagnosticButtonId,
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: AlignmentDirectional.centerStart),
                  onPressed: onOpenDiagnostic,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l10n.pushDelivery_action_openDiagnostic),
                      const Icon(Icons.keyboard_arrow_right, size: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
