import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/widgets/widgets.dart';

import '../widgets/widgets.dart';
import 'call_center_screen_styles.dart';
import 'call_center_tab_screen_watch.dart';

/// The queues as a section of the bottom menu: the same bar every section
/// carries, so the header does not change from tab to tab.
class CallCenterTabScreen extends StatelessWidget {
  const CallCenterTabScreen({super.key, required this.title, required this.watchTitle});

  /// The title of the bar outside a watch: the name of the app, the same in
  /// every section of the bottom menu.
  final Widget title;

  /// The heading of the screen on a watch, which has no bar: the section's own
  /// name, as the hub shows it.
  final String watchTitle;

  @override
  Widget build(BuildContext context) => AdaptiveLayout(
    handset: _handset,
    watch: (_) => CallCenterTabScreenWatch(title: watchTitle),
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
          Theme.of(context).extension<CallCenterScreenStyles>()?.primary?.appBarBlurredSurface,
        ),
      ),
      body: const CallCenterBody(),
    );
  }
}
