import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/extended_text_style.dart';

import '../theme_style_factory.dart';
import 'theme_image_style.dart';

class LoginModeSelectScreenStyleFactory implements ThemeStyleFactory<LoginModeSelectScreenStyles> {
  LoginModeSelectScreenStyleFactory(this.config, this.colors, this.defaultFontFamily, {this.appBarTheme});

  final LoginModeSelectPageConfig? config;
  final ColorScheme colors;
  final String? defaultFontFamily;
  final AppBarTheme? appBarTheme;

  @override
  LoginModeSelectScreenStyles create() {
    final pictureLogoStyle = ThemeImageStyleFactory(source: config?.mainLogo).create();
    final backgroundDecoration = config?.greetingTextStyle?.toExtendedTextDecoration();
    final backgroundStyle = config?.background?.toStyle();

    var textStyle = TextStyle(
      color: colors.onPrimary,
      fontWeight: FontWeight.w600,
    ).merge(config?.greetingTextStyle?.toTextStyle(defaultFontFamily: defaultFontFamily));

    if (backgroundDecoration != null) {
      textStyle = textStyle.copyWith(backgroundColor: null);
    }

    return LoginModeSelectScreenStyles(
      primary: LoginModeSelectScreenStyle(
        background: backgroundStyle,
        contentThemeOverride: config?.themeOverride.mode.toThemeMode(),
        applyToAppBar: config?.themeOverride.applyToAppBar,
        systemUiOverlayStyle: config?.systemUiOverlayStyle?.toSystemUiOverlayStyle(colors.brightness),
        pictureLogoStyle: pictureLogoStyle,
        onboardingTextStyle: ExtendedTextStyle(textStyle: textStyle, decoration: backgroundDecoration),
        signInTypeButton: config?.buttonSignupStyleType,
        signUpTypeButton: config?.buttonLoginStyleType,
        secondaryActionColor: _secondaryActionColor(textStyle, backgroundDecoration, backgroundStyle),
        appBarBlurredSurface: config?.appBarBlurredSurface?.toStyle(),
        appBarTheme: appBarTheme,
        watchLayout: config?.watch.layout,
        watchActionAlignment: config?.watch.actionAlignment,
        watchLogoScale: config?.watch.logoRender?.scale,
        watchLogoPadding: config?.watch.logoRender?.padding?.toEdgeInsets(),
        watchLogoAlignment: config?.watch.logoRender?.alignment?.geometry,
        watchGreetingMaxLines: config?.watch.greetingMaxLines,
      ),
    );
  }

  /// Without a plate of its own the greeting's colour is the one the brand
  /// set against the page, so an action on the page takes it too. On a plate
  /// that colour answers the plate: a solid page then gets whichever of the
  /// scheme's pair stands out on it, and a gradient or an image the phone
  /// landing's own colour for what sits on the page.
  Color _secondaryActionColor(TextStyle greeting, ExtendedTextDecoration? plate, BackgroundStyle? background) {
    final hasPlate = plate != null || greeting.backgroundColor != null;
    final greetingColor = greeting.color;
    if (!hasPlate && greetingColor != null) return greetingColor;

    if (background is SolidBackgroundStyle) {
      final page = background.color.computeLuminance();
      final dark = (colors.onSurface.computeLuminance() - page).abs();
      final light = (colors.surface.computeLuminance() - page).abs();
      return dark >= light ? colors.onSurface : colors.surface;
    }
    return colors.onPrimary;
  }
}
