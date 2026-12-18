import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../cubit/attachments_settings_cubit.dart';
import '../widgets/attachments_cache_usage_chart.dart';
import '../widgets/attachments_settings_choice_tile.dart';

/// What the app does with the files of received messages: how large a file
/// is fetched ahead on Wi-Fi and on the mobile network, and the cache they
/// are kept in - its size with Clear, how long a file not used is kept and
/// the size the cache is kept under. Laid out as the rows of the storage
/// screen are, which this screen is to be merged with.
class AttachmentsSettingsScreen extends StatelessWidget {
  const AttachmentsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings_ListViewTileTitle_attachments), leading: const ExtBackButton()),
      body: SemanticId(
        identifier: attachmentsSettingsScreenId,
        child: BlocBuilder<AttachmentsSettingsCubit, AttachmentsSettingsState>(
          builder: (context, state) {
            final cubit = context.read<AttachmentsSettingsCubit>();
            final settings = state.settings;
            return ListView(
              children: [
                _AttachmentsSettingsHeading(title: l10n.attachmentsSettings_Heading_autoDownload),
                AttachmentsSettingsChoiceTile(
                  identifier: attachmentsSettingsWifiLimitId,
                  row: 'wifiLimit',
                  icon: Icons.wifi,
                  title: l10n.attachmentsSettings_Tile_wifiLimit,
                  options: AttachmentsSettings.downloadLimitStepsMb,
                  value: settings.wifiLimitMb,
                  label: (mb) => _downloadLimit(l10n, mb),
                  onChosen: (mb) => cubit.setSettings(settings.copyWith(wifiLimitMb: mb)),
                ),
                AttachmentsSettingsChoiceTile(
                  identifier: attachmentsSettingsMobileLimitId,
                  row: 'mobileLimit',
                  icon: Icons.signal_cellular_alt,
                  title: l10n.attachmentsSettings_Tile_mobileLimit,
                  options: AttachmentsSettings.downloadLimitStepsMb,
                  value: settings.mobileLimitMb,
                  label: (mb) => _downloadLimit(l10n, mb),
                  onChosen: (mb) => cubit.setSettings(settings.copyWith(mobileLimitMb: mb)),
                ),
                const Divider(height: 1),
                _AttachmentsSettingsHeading(title: l10n.attachmentsSettings_Heading_storage),
                _AttachmentsCacheTile(state: state, onClear: cubit.clear),
                AttachmentsSettingsChoiceTile(
                  identifier: attachmentsSettingsKeepDaysId,
                  row: 'keepDays',
                  icon: Icons.history,
                  title: l10n.attachmentsSettings_Tile_keepDays,
                  options: AttachmentsSettings.keepDaysSteps,
                  value: settings.keepDays,
                  label: (days) => _period(l10n, days),
                  onChosen: (days) => cubit.setSettings(settings.copyWith(keepDays: days)),
                ),
                AttachmentsSettingsChoiceTile(
                  identifier: attachmentsSettingsSizeLimitId,
                  row: 'sizeLimit',
                  icon: Icons.sd_storage_outlined,
                  title: l10n.attachmentsSettings_Tile_sizeLimit,
                  options: AttachmentsSettings.cacheLimitStepsMb,
                  value: settings.cacheLimitMb,
                  label: (mb) => _sizeLimit(l10n, mb),
                  onChosen: (mb) => cubit.setSettings(settings.copyWith(cacheLimitMb: mb)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _downloadLimit(AppLocalizations l10n, int mb) => mb == 0
      ? l10n.attachmentsSettings_Value_off
      : l10n.attachmentsSettings_Value_upTo(l10n.cacheManagement_Label_sizeMegabytes('$mb'));

  static String _period(AppLocalizations l10n, int days) => switch (days) {
    7 => l10n.attachmentsSettings_Value_week,
    365 => l10n.attachmentsSettings_Value_year,
    _ when days % 30 == 0 => l10n.attachmentsSettings_Value_months(days ~/ 30),
    _ => l10n.attachmentsSettings_Value_days(days),
  };

  static String _sizeLimit(AppLocalizations l10n, int mb) {
    if (mb == 0) return l10n.attachmentsSettings_Value_noLimit;
    if (mb % 1024 == 0) return l10n.cacheManagement_Label_sizeGigabytes('${mb ~/ 1024}');
    return l10n.cacheManagement_Label_sizeMegabytes('$mb');
  }
}

/// The name of a group of rows.
class _AttachmentsSettingsHeading extends StatelessWidget {
  const _AttachmentsSettingsHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Semantics(
        header: true,
        child: Text(title, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
      ),
    );
  }
}

/// The files kept on this device: what they are, their size, and Clear - as
/// a section of the storage screen shows its own.
class _AttachmentsCacheTile extends StatelessWidget {
  const _AttachmentsCacheTile({required this.state, required this.onClear});

  final AttachmentsSettingsState state;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final bytes = state.cacheBytes;
    final usage = state.cacheUsage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: const Icon(Icons.storage),
          title: Text(l10n.attachmentsSettings_Cache_title),
          subtitle: Text(l10n.attachmentsSettings_Cache_description, style: theme.textTheme.bodySmall),
          // Only the size gives way to the spinner while the cache is
          // measured again: the chart keeps the last measure, so the rows
          // under it do not move.
          trailing: state.measuring
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : bytes != null
              ? Text(formatBytes(bytes, l10n), style: theme.textTheme.titleSmall)
              : Text(l10n.cacheManagement_Label_unknown, style: theme.textTheme.titleSmall),
        ),
        if (usage != null && usage.total > 0)
          Padding(
            // Under the text of the row above, past its icon.
            padding: const EdgeInsets.fromLTRB(56, 10, 24, 4),
            child: AttachmentsCacheUsageChart(usage: usage),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 4),
            child: SemanticAction(
              identifier: attachmentsSettingsClearId,
              child: TextButton.icon(
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(l10n.cacheManagement_Button_clear),
                onPressed: state.clearing ? null : onClear,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
