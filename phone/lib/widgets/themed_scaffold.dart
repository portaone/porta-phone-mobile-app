import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/theme.dart';

/// A wrapper around [Scaffold] that provides enhanced theming and background capabilities.
///
/// This widget allows for:
/// - Custom background styles (Solid, Gradient, Image) via [BackgroundStyle].
/// - Automatic theme mode overriding (forcing light or dark mode) for the content
///   or the entire scaffold using the app's defined [ThemeProvider].
class ThemedScaffold extends StatelessWidget {
  const ThemedScaffold({
    super.key,
    required this.body,
    this.background,
    this.contentThemeOverride = ThemeMode.system,
    this.applyToAppBar = true,
    this.appBarTheme,
    this.appBarLeading,
    this.appBar,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.floatingActionButtonAnimator,
    this.persistentFooterButtons,
    this.persistentFooterAlignment = AlignmentDirectional.centerEnd,
    this.persistentFooterDecoration,
    this.drawer,
    this.onDrawerChanged,
    this.endDrawer,
    this.onEndDrawerChanged,
    this.bottomNavigationBar,
    this.bottomSheet,
    this.backgroundColor,
    this.resizeToAvoidBottomInset,
    this.primary = true,
    this.extendBody = false,
    this.extendBodyBehindAppBar = false,
    this.drawerScrimColor,
    this.drawerEdgeDragWidth,
    this.drawerEnableOpenDragGesture = true,
    this.endDrawerEnableOpenDragGesture = true,
    this.restorationId,
  });

  /// The primary content of the scaffold.
  final Widget body;

  /// Configuration for the scaffold's background (e.g., Gradient, Image).
  final BackgroundStyle? background;

  /// Determines if the theme brightness should be forced to Light or Dark.
  final ThemeMode? contentThemeOverride;

  /// If true, the [contentThemeOverride] is applied to the entire Scaffold (including [appBar]).
  /// If false, it is applied only to the [body], allowing the [appBar] to retain the global theme.
  final bool applyToAppBar;

  /// The page-level app bar theme (the page's bar override cascaded over the
  /// global bar config). When set, every [AppBar] under this scaffold resolves
  /// against it instead of the global [ThemeData.appBarTheme].
  final AppBarTheme? appBarTheme;

  /// The page-level leading picture of the main tabs' bar, layered the same
  /// way as [appBarTheme] and for the same reason left out under an override
  /// theme that covers the bar.
  final AppBarLeadingStyle? appBarLeading;

  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final FloatingActionButtonAnimator? floatingActionButtonAnimator;
  final List<Widget>? persistentFooterButtons;
  final AlignmentDirectional persistentFooterAlignment;
  final BoxDecoration? persistentFooterDecoration;
  final Widget? drawer;
  final DrawerCallback? onDrawerChanged;
  final Widget? endDrawer;
  final DrawerCallback? onEndDrawerChanged;
  final Widget? bottomNavigationBar;
  final Widget? bottomSheet;
  final Color? backgroundColor;
  final bool? resizeToAvoidBottomInset;
  final bool primary;
  final bool extendBody;
  final bool extendBodyBehindAppBar;
  final Color? drawerScrimColor;
  final double? drawerEdgeDragWidth;
  final bool drawerEnableOpenDragGesture;
  final bool endDrawerEnableOpenDragGesture;
  final String? restorationId;

  @override
  Widget build(BuildContext context) {
    // Get the ThemeProvider to access the app's true definitions of Light/Dark themes
    final themeProvider = ThemeProvider.of(context);
    final effectiveContentThemeOverride = contentThemeOverride ?? ThemeMode.system;

    // Resolve the specific ThemeData if an override is requested
    ThemeData? overrideTheme;
    if (effectiveContentThemeOverride == ThemeMode.light) {
      overrideTheme = themeProvider.light();
    } else if (effectiveContentThemeOverride == ThemeMode.dark) {
      overrideTheme = themeProvider.dark();
    }

    // Determine background color.
    final effectiveBackgroundColor = switch (background) {
      SolidBackgroundStyle s => s.color,
      _ => backgroundColor ?? overrideTheme?.scaffoldBackgroundColor,
    };

    final effectiveExtendBodyBehindAppBar =
        extendBodyBehindAppBar || (background is GradientBackgroundStyle || background is ImageBackgroundStyle);

    Widget currentBody = _BackgroundLayer(background: background, child: body);

    // Apply override ONLY to body (AppBar keeps global theme)
    if (overrideTheme != null && !applyToAppBar) {
      currentBody = Theme(data: overrideTheme, child: currentBody);
    }

    Widget scaffold = Scaffold(
      backgroundColor: effectiveBackgroundColor,
      extendBody: extendBody,
      extendBodyBehindAppBar: effectiveExtendBodyBehindAppBar,
      appBar: appBar,
      body: currentBody,
      floatingActionButton: floatingActionButton,
      floatingActionButtonLocation: floatingActionButtonLocation,
      floatingActionButtonAnimator: floatingActionButtonAnimator,
      persistentFooterButtons: persistentFooterButtons,
      persistentFooterAlignment: persistentFooterAlignment,
      persistentFooterDecoration: persistentFooterDecoration,
      drawer: drawer,
      onDrawerChanged: onDrawerChanged,
      endDrawer: endDrawer,
      onEndDrawerChanged: onEndDrawerChanged,
      drawerScrimColor: drawerScrimColor,
      bottomNavigationBar: bottomNavigationBar,
      bottomSheet: bottomSheet,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      primary: primary,
      drawerEdgeDragWidth: drawerEdgeDragWidth,
      drawerEnableOpenDragGesture: drawerEnableOpenDragGesture,
      endDrawerEnableOpenDragGesture: endDrawerEnableOpenDragGesture,
      restorationId: restorationId,
    );

    // CASE B: Apply override to the entire Scaffold (Body + AppBar + Drawers).
    // The page-level [appBarTheme] is NOT layered here: it was baked against
    // the ambient brightness's color scheme, so putting it on top of the
    // opposite-brightness override would paint wrong-brightness bar colors.
    // The override theme carries its own bar theme instead. The page's
    // [appBarLeading] is layered all the same: a picture and its fill are
    // not derived from the color scheme, and a page that darkens its bar is
    // the very page that needs its own, lighter picture.
    if (overrideTheme != null && applyToAppBar) {
      scaffold = Theme(data: _withLeading(overrideTheme), child: scaffold);
    } else if (appBarTheme != null || appBarLeading != null) {
      scaffold = Theme(
        data: _withLeading(Theme.of(context).copyWith(appBarTheme: appBarTheme)),
        child: scaffold,
      );
    }

    return scaffold;
  }

  // Extensions are keyed by type, so the page's picture replaces the global one.
  ThemeData _withLeading(ThemeData theme) {
    final leading = appBarLeading;
    if (leading == null) return theme;
    return theme.copyWith(extensions: [...theme.extensions.values, leading]);
  }
}

/// The scaffold's body over its [background]: a gradient or an image is painted here, under the
/// body, so that everything the body draws lands over it. A solid background is the scaffold's
/// own color and needs no layer.
///
/// The background also fills the page transitions of any navigator inside the body. The Material
/// transitions paint a fill (by default [ColorScheme.surface]) behind the leaving page, assuming
/// opaque pages over nothing; here the pages lie over this background, so that fill would cover it
/// for the length of every transition. A gradient or an image leaves the fill transparent, so the
/// background shows through; a solid background fills with its own color.
class _BackgroundLayer extends StatelessWidget {
  const _BackgroundLayer({required this.background, required this.child});

  final BackgroundStyle? background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fill = _transitionFillOf(background);
    final content = fill == null ? child : _TransitionFill(fill: fill, child: child);
    final decoration = _decorationOf(background);
    if (decoration == null) return content;
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: decoration,
      // A transparent Material above the background so descendants that paint as Ink on the
      // nearest Material (ListTile.tileColor, Ink) render over the gradient/image instead of
      // under it - otherwise this decoration Container hides those colors.
      child: Material(type: MaterialType.transparency, child: content),
    );
  }

  static BoxDecoration? _decorationOf(BackgroundStyle? style) {
    return switch (style) {
      GradientBackgroundStyle g => BoxDecoration(gradient: g.gradient),
      ImageBackgroundStyle i => BoxDecoration(
        color: Colors.transparent,
        image: DecorationImage(image: NetworkImage(i.imageUrl), fit: i.fit, opacity: i.opacity),
      ),
      _ => null,
    };
  }

  static Color? _transitionFillOf(BackgroundStyle? style) {
    return switch (style) {
      GradientBackgroundStyle() || ImageBackgroundStyle() => Colors.transparent,
      SolidBackgroundStyle s => s.color,
      null => null,
    };
  }
}

/// [child] under a copy of the ambient theme whose page transitions fill with [fill]. Only the
/// builders that paint a fill are rebuilt; every other builder, and so every platform's motion, is
/// kept.
///
/// The copy is kept while the ambient theme and [fill] stay equal. A builder has no equality of its
/// own, so a copy made anew on every build would never equal the last one, and every widget under
/// it that reads the theme would rebuild whenever the scaffold does.
class _TransitionFill extends StatefulWidget {
  const _TransitionFill({required this.fill, required this.child});

  final Color fill;
  final Widget child;

  @override
  State<_TransitionFill> createState() => _TransitionFillState();
}

class _TransitionFillState extends State<_TransitionFill> {
  ThemeData? _source;
  Color? _fill;
  ThemeData? _filledTheme;

  @override
  Widget build(BuildContext context) {
    final source = Theme.of(context);
    if (_filledTheme == null || source != _source || widget.fill != _fill) {
      _source = source;
      _fill = widget.fill;
      _filledTheme = _withFill(source, widget.fill);
    }
    return Theme(data: _filledTheme!, child: widget.child);
  }

  static ThemeData _withFill(ThemeData theme, Color fill) {
    final builders = theme.pageTransitionsTheme.builders.map(
      (platform, builder) => MapEntry(platform, _filled(builder, fill)),
    );
    return theme.copyWith(pageTransitionsTheme: PageTransitionsTheme(builders: builders));
  }

  static PageTransitionsBuilder _filled(PageTransitionsBuilder builder, Color fill) {
    return switch (builder) {
      PredictiveBackPageTransitionsBuilder() => PredictiveBackPageTransitionsBuilder(fallbackColor: fill),
      PredictiveBackFullscreenPageTransitionsBuilder() => PredictiveBackFullscreenPageTransitionsBuilder(
        fallbackColor: fill,
      ),
      FadeForwardsPageTransitionsBuilder() => FadeForwardsPageTransitionsBuilder(backgroundColor: fill),
      ZoomPageTransitionsBuilder z => ZoomPageTransitionsBuilder(
        allowSnapshotting: z.allowSnapshotting,
        allowEnterRouteSnapshotting: z.allowEnterRouteSnapshotting,
        backgroundColor: fill,
      ),
      _ => builder,
    };
  }
}
