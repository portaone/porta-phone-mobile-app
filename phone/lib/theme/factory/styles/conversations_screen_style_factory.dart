import 'package:material_ui/material_ui.dart';

import 'package:theme_schema/models/theme_page_config.dart';

import 'package:webtrit_phone/features/messaging/features/conversations/view/conversations_screen_style.dart';
import 'package:webtrit_phone/features/messaging/features/conversations/view/conversations_screen_styles.dart';

import 'package:webtrit_phone/theme/extension/extension.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';

import '../theme_style_factory.dart';

class ConversationsScreenStyleFactory implements ThemeStyleFactory<ConversationsScreenStyles> {
  ConversationsScreenStyleFactory(this.colors, this.config, {this.appBarTheme, this.appBarLeading});

  final ColorScheme colors;
  final ConversationsPageConfig config;
  final AppBarTheme? appBarTheme;
  final AppBarLeadingStyle? appBarLeading;

  @override
  ConversationsScreenStyles create() {
    final backgroundStyle = config.background?.toStyle();

    return ConversationsScreenStyles(
      primary: ConversationsScreenStyle(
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
