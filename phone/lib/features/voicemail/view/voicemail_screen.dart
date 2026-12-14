import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/l10n/app_localizations.g.mapper.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../widgets/widgets.dart';
import 'voicemail_screen_watch.dart';

/// Voicemail as it is reached from the settings list: under a header of its
/// own, with the actions that manage the mailbox.
class VoicemailScreen extends StatelessWidget {
  const VoicemailScreen({super.key});

  @override
  Widget build(BuildContext context) => AdaptiveLayout(handset: _handset, watch: (_) => const VoicemailScreenWatch());

  Widget _handset(BuildContext context) {
    return Scaffold(
      appBar: PageAppBar(
        title: Text(context.l10n.voicemail_Widget_screenTitle),
        actions: [
          if (context.read<AppCacheManager>().sections.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.storage),
              tooltip: context.l10n.cacheManagement_Widget_screenTitle,
              onPressed: () => _onOpenCacheManagement(context),
            ),
          const VoicemailRestoreAction(),
          const VoicemailDeleteAction(offersDeleteAll: true),
        ],
        rows: const [VoicemailFilterRow()],
      ),
      // A forward comes back through the root, and the page has to return to
      // the settings list when it is closed.
      body: const VoicemailBody(origin: voicemailSettingsRoute),
    );
  }

  /// Clearing the voicemail cache deletes files the player may hold open, so
  /// playback stops before the cache management screen opens on top.
  void _onOpenCacheManagement(BuildContext context) {
    unawaited(context.read<AudioPlaybackService>().stop());
    context.router.navigate(const CacheManagementScreenPageRoute());
  }
}
