import 'package:material_ui/material_ui.dart';

import 'package:theme_schema/models/theme_page_config.dart';

import 'package:webtrit_phone/features/favorites/view/favorites_screen_style.dart';
import 'package:webtrit_phone/features/favorites/view/favorites_screen_styles.dart';

import 'package:webtrit_phone/theme/extension/extension.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';

import '../theme_style_factory.dart';

class FavoritesScreenStyleFactory implements ThemeStyleFactory<FavoritesScreenStyles> {
  FavoritesScreenStyleFactory(this.colors, this.config, {this.appBarTheme, this.appBarLeading});

  final ColorScheme colors;
  final FavoritesPageConfig config;
  final AppBarTheme? appBarTheme;
  final AppBarLeadingStyle? appBarLeading;

  @override
  FavoritesScreenStyles create() {
    final backgroundStyle = config.background?.toStyle();

    return FavoritesScreenStyles(
      primary: FavoritesScreenStyle(
        background: backgroundStyle,
        appBarBlurredSurface: config.appBarBlurredSurface?.toStyle(),
        contentThemeOverride: config.themeOverride.mode.toThemeMode(),
        applyToAppBar: config.themeOverride.applyToAppBar,
        appBarTheme: appBarTheme,
        appBarLeading: appBarLeading,
      ),
    );
  }
}
