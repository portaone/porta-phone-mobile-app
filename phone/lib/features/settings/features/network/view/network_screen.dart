import 'package:material_ui/material_ui.dart';
import 'package:webtrit_phone/app/keys.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/router/app_router.dart';

import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../../../widgets/widgets.dart';
import '../extensions/extensions.dart';
import '../bloc/network_cubit.dart';
import '../models/incoming_call_type_model.dart';
import '../widgets/widgets.dart';
import 'incoming_call_type_screen.dart';
import 'network_screen_watch.dart';

class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key});

  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  late final NetworkCubit _cubit = context.read<NetworkCubit>();

  @override
  Widget build(BuildContext context) => AdaptiveLayout(
    handset: _handset,
    watch: (_) => NetworkScreenWatch(onTypeReminder: _showTypeReminder, onBatteryWarning: _warnOfBatteryOptimization),
  );

  Widget _handset(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.settings_ListViewTileTitle_network), leading: const ExtBackButton()),
      body: BlocConsumer<NetworkCubit, NetworkState>(
        listenWhen: (previous, current) {
          return previous.incomingCallType != current.incomingCallType;
        },
        listener: (context, state) => _onIncomingTypeChanged(state),
        builder: (context, state) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                GroupTitleListTile(titleData: context.l10n.settings_network_incomingCallType_title),
                for (final (index, item) in state.incomingCallTypeModels.indexed) ...[
                  if (index > 0) const ListTileSeparator(),
                  _typeItem(context, item),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// A type's item: its name, whether it is the one in use, a short line. Only the type the
  /// warning is about carries the sign.
  Widget _typeItem(BuildContext context, IncomingCallTypeModel item) {
    final type = item.incomingCallType;
    final isPush = type == IncomingCallType.pushNotification;

    return BlocSelector<PushDeliveryCubit, PushDeliveryState, bool>(
      selector: (delivery) => isPush && delivery.warns,
      builder: (context, warns) => IncomingCallTypeItem(
        identifier: settingsOptionId(settingsIncomingCallTypeRowIdPrefix, type.name),
        warningIdentifier: settingsOptionId(settingsIncomingCallTypeWarningIdPrefix, type.name),
        title: type.titleL10n(context),
        summary: type.summaryL10n(context),
        inUse: item.selected,
        warns: warns,
        onTap: () => _openType(type),
      ),
    );
  }

  /// Opens the screen of [type] over this one. It shares this screen's cubit: a switch made
  /// there is seen here at once, and what follows a switch stays with [_onIncomingTypeChanged].
  void _openType(IncomingCallType type) {
    final pushDelivery = context.read<PushDeliveryCubit>();
    final router = context.router;

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: _cubit),
            BlocProvider.value(value: pushDelivery),
          ],
          child: IncomingCallTypeScreen(
            type: type,
            onOpenDiagnostic: () => router.navigate(const DiagnosticScreenPageRoute()),
          ),
        ),
      ),
    );
  }

  Future<void> _onIncomingTypeChanged(NetworkState state) async {
    if (state.isSelectedTypeInRemainder) await _showTypeReminder(state.incomingCallType);
    if (state.incomingCallType == IncomingCallType.socket) await _checkAndShowBatteryWarning();
  }

  Future<void> _showTypeReminder(IncomingCallType type) async {
    final title = type.remainderTitleL10n(context);
    final description = type.remainderDescriptionL10n(context);

    if (context.mounted && title != null && description != null) {
      await AcknowledgeDialog.show(context, title: title, content: description);
    }
  }

  Future<void> _checkAndShowBatteryWarning() => _warnOfBatteryOptimization(
    () => showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.batteryOptimizationWarningTitle),
        content: Text(ctx.l10n.batteryOptimizationWarningContent),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.l10n.alertDialogActions_no)),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(ctx.l10n.batteryOptimizationWarningOpenSettings),
          ),
        ],
      ),
    ),
  );

  /// Where calls over the persistent connection need the battery exemption the
  /// app lacks, asks through [ask] whether to open the battery settings, and
  /// opens them on a yes.
  Future<void> _warnOfBatteryOptimization(Future<bool?> Function() ask) async {
    final needsWarning = await _cubit.isSocketMissingBatteryExemption();
    if (!needsWarning || !mounted) return;

    final openSettings = await ask();
    if (openSettings == true && mounted) {
      await _cubit.openBatterySettings();
    }
  }
}
