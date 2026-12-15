import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../favorites.dart';
import 'favorites_screen_style.dart';
import 'favorites_screen_styles.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({
    super.key,
    this.title,
    required this.watchTitle,
    required this.transferEnabled,
    required this.videoEnabled,
    required this.chatsEnabled,
    required this.smssEnabled,
    required this.cdrsEnabled,
    this.smsSenderRules = SmsSenderRules.any,
    this.style,
  });

  /// The title of the bar outside a watch: the name of the app, the same in
  /// every section of the bottom menu.
  final Widget? title;

  /// The heading of the screen on a watch, which has no bar: the section's own
  /// name, as the hub shows it.
  final String watchTitle;

  final bool transferEnabled;
  final bool videoEnabled;
  final bool chatsEnabled;
  final bool smssEnabled;
  final bool cdrsEnabled;

  /// Which of the user's numbers a new SMS may go from; one that may not is
  /// offered disabled, never taken by itself.
  final SmsSenderRules smsSenderRules;

  final FavoritesScreenStyle? style;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final _reorder = FavoritesReorderController();

  @override
  void dispose() {
    _reorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveLayout(
      handset: _handset,
      watch: (_) =>
          FavoritesScreenWatch(title: widget.watchTitle, cdrsEnabled: widget.cdrsEnabled, style: widget.style),
    );
  }

  Widget _handset(BuildContext context) {
    final themeData = Theme.of(context);
    final effectiveStyle = widget.style ?? themeData.extension<FavoritesScreenStyles>()?.primary;
    final mediaQueryData = MediaQuery.of(context);
    final topPadding = kToolbarHeight + mediaQueryData.padding.top;

    return ThemedScaffold(
      background: effectiveStyle?.background,
      contentThemeOverride: effectiveStyle?.contentThemeOverride ?? ThemeMode.system,
      applyToAppBar: effectiveStyle?.applyToAppBar ?? true,
      appBarTheme: effectiveStyle?.appBarTheme,
      extendBodyBehindAppBar: true,
      appBar: MainAppBar(
        title: widget.title,
        context: context,
        flexibleSpace: BlurredSurface.fromStyle(effectiveStyle?.appBarBlurredSurface),
      ),
      floatingActionButton: FavoritesReorderButton(
        controller: _reorder,
        identifier: favoritesReorderId,
        bottomPadding: mediaQueryData.padding.bottom,
      ),
      body: ListenableBuilder(
        listenable: _reorder,
        builder: (context, _) => FavoritesList(
          reorderMode: _reorder.active,
          onReorderStart: _reorder.dragStarted,
          onReorderEnd: _reorder.dragEnded,
          topPadding: topPadding,
          transferEnabled: widget.transferEnabled,
          videoEnabled: widget.videoEnabled,
          chatsEnabled: widget.chatsEnabled,
          smssEnabled: widget.smssEnabled,
          smsSenderRules: widget.smsSenderRules,
          cdrsEnabled: widget.cdrsEnabled,
        ),
      ),
    );
  }
}
