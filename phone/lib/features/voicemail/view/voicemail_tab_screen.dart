import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../widgets/widgets.dart';
import 'voicemail_screen_styles.dart';
import 'voicemail_tab_screen_watch.dart';

/// Voicemail as a section of the bottom menu: the same list under the bar
/// every section carries.
///
/// The actions that manage the mailbox are not here. Clearing the media cache
/// opens a screen that lives inside settings, and emptying the mailbox is
/// destructive over everything there is; both belong where the feature is
/// managed. What is left is the delete control for messages picked by hand,
/// which shows itself only once something is picked.
class VoicemailTabScreen extends StatelessWidget {
  const VoicemailTabScreen({super.key, required this.title, required this.watchTitle});

  /// The title of the bar outside a watch: the name of the app, the same in
  /// every section of the bottom menu.
  final Widget title;

  /// The heading of the screen on a watch, which has no bar: the section's own
  /// name, as the hub shows it.
  final String watchTitle;

  @override
  Widget build(BuildContext context) => AdaptiveLayout(
    handset: _handset,
    watch: (_) => VoicemailTabScreenWatch(title: watchTitle),
  );

  Widget _handset(BuildContext context) {
    return ThemedScaffold(
      // The configured bar is transparent; the tint that keeps it from reading
      // as part of the background comes from this section's page style.
      extendBodyBehindAppBar: true,
      appBar: MainAppBar(
        title: title,
        context: context,
        flexibleSpace: BlurredSurface.fromStyle(
          Theme.of(context).extension<VoicemailScreenStyles>()?.primary?.appBarBlurredSurface,
        ),
        actions: const [VoicemailRestoreAction(), VoicemailDeleteAction(offersDeleteAll: false)],
        bottom: const VoicemailFilterRow(),
      ),
      // No inset of its own: the body runs behind the bar and Scaffold already
      // hands it a MediaQuery whose top padding is the bar plus the status bar,
      // which a list with no padding of its own takes.
      body: const VoicemailBody(origin: voicemailTabRoute),
    );
  }
}
