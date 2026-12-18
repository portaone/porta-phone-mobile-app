import 'package:material_ui/material_ui.dart';

import 'package:theme_schema/models/theme_page_config.dart';
import 'package:webtrit_phone/features/contacts/view/contacts_screen_style.dart';
import 'package:webtrit_phone/features/contacts/view/contacts_screen_styles.dart';
import 'package:webtrit_phone/theme/extension/extension.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';

import '../theme_style_factory.dart';

class ContactsScreenStyleFactory implements ThemeStyleFactory<ContactsScreenStyles> {
  ContactsScreenStyleFactory(this.colors, this.config, {this.appBarTheme, this.appBarLeading});

  final ColorScheme colors;
  final ContactsPageConfig config;
  final AppBarTheme? appBarTheme;
  final AppBarLeadingStyle? appBarLeading;

  @override
  ContactsScreenStyles create() {
    final backgroundStyle = config.background?.toStyle();

    return ContactsScreenStyles(
      primary: ContactsScreenStyle(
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
