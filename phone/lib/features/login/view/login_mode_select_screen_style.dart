import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/blurred_surface.dart';
import 'package:webtrit_phone/widgets/extended_text_style.dart';

class LoginModeSelectScreenStyle with Diagnosticable {
  const LoginModeSelectScreenStyle({
    this.background,
    this.signInTypeButton,
    this.signUpTypeButton,
    this.secondaryActionColor,
    this.systemUiOverlayStyle,
    this.pictureLogoStyle,
    this.onboardingTextStyle,
    this.contentThemeOverride,
    this.applyToAppBar,
    this.appBarBlurredSurface,
    this.appBarTheme,
    this.watchLayout,
    this.watchActionAlignment,
    this.watchLogoScale,
    this.watchLogoPadding,
    this.watchLogoAlignment,
    this.watchGreetingMaxLines,
  });

  final BackgroundStyle? background;
  final ElevatedButtonStyleType? signInTypeButton;
  final ElevatedButtonStyleType? signUpTypeButton;

  /// A borderless or outlined action that sits directly on the page's
  /// background, so its colour answers that background rather than a button's
  /// or the greeting's own plate.
  final Color? secondaryActionColor;
  final SystemUiOverlayStyle? systemUiOverlayStyle;
  final ThemeImageStyle? pictureLogoStyle;
  final ExtendedTextStyle? onboardingTextStyle;
  final ThemeMode? contentThemeOverride;
  final bool? applyToAppBar;
  final BlurredSurfaceStyle? appBarBlurredSurface;
  final AppBarTheme? appBarTheme;

  /// How the landing is arranged on a watch face; null keeps the brand
  /// first. The phone's landing does not read it.
  final LoginModeSelectWatchLayout? watchLayout;

  /// Where the way in and the greeting of an action-first watch landing sit
  /// when the face has room to spare; null keeps them on the bottom.
  final LoginModeSelectWatchAlignment? watchActionAlignment;

  /// How much the watch's logo is scaled from the height its arrangement
  /// gives it; null keeps that height.
  final double? watchLogoScale;

  /// Room around the watch's logo; null leaves none.
  final EdgeInsets? watchLogoPadding;

  /// Where the watch's logo sits across the face; null centres it.
  final AlignmentGeometry? watchLogoAlignment;

  /// The most lines of the greeting a watch landing shows before cutting it
  /// with a way to the rest; null leaves it to the arrangement.
  final int? watchGreetingMaxLines;

  LoginModeSelectScreenStyle copyWith({
    BackgroundStyle? background,
    ElevatedButtonStyleType? signInTypeButton,
    ElevatedButtonStyleType? signUpTypeButton,
    Color? secondaryActionColor,
    SystemUiOverlayStyle? systemUiOverlayStyle,
    ThemeImageStyle? pictureLogoStyle,
    ExtendedTextStyle? onboardingTextStyle,
    ThemeMode? contentThemeOverride,
    bool? applyToAppBar,
    BlurredSurfaceStyle? appBarBlurredSurface,
    AppBarTheme? appBarTheme,
    LoginModeSelectWatchLayout? watchLayout,
    LoginModeSelectWatchAlignment? watchActionAlignment,
    double? watchLogoScale,
    EdgeInsets? watchLogoPadding,
    AlignmentGeometry? watchLogoAlignment,
    int? watchGreetingMaxLines,
  }) {
    return LoginModeSelectScreenStyle(
      background: background ?? this.background,
      signInTypeButton: signInTypeButton ?? this.signInTypeButton,
      signUpTypeButton: signUpTypeButton ?? this.signUpTypeButton,
      secondaryActionColor: secondaryActionColor ?? this.secondaryActionColor,
      systemUiOverlayStyle: systemUiOverlayStyle ?? this.systemUiOverlayStyle,
      pictureLogoStyle: pictureLogoStyle ?? this.pictureLogoStyle,
      onboardingTextStyle: onboardingTextStyle ?? this.onboardingTextStyle,
      contentThemeOverride: contentThemeOverride ?? this.contentThemeOverride,
      applyToAppBar: applyToAppBar ?? this.applyToAppBar,
      appBarBlurredSurface: appBarBlurredSurface ?? this.appBarBlurredSurface,
      appBarTheme: appBarTheme ?? this.appBarTheme,
      watchLayout: watchLayout ?? this.watchLayout,
      watchActionAlignment: watchActionAlignment ?? this.watchActionAlignment,
      watchLogoScale: watchLogoScale ?? this.watchLogoScale,
      watchLogoPadding: watchLogoPadding ?? this.watchLogoPadding,
      watchLogoAlignment: watchLogoAlignment ?? this.watchLogoAlignment,
      watchGreetingMaxLines: watchGreetingMaxLines ?? this.watchGreetingMaxLines,
    );
  }

  static LoginModeSelectScreenStyle merge(LoginModeSelectScreenStyle? a, LoginModeSelectScreenStyle? b) {
    if (a == null) return b ?? const LoginModeSelectScreenStyle();
    if (b == null) return a;

    return LoginModeSelectScreenStyle(
      background: b.background ?? a.background,
      signInTypeButton: b.signInTypeButton ?? a.signInTypeButton,
      signUpTypeButton: b.signUpTypeButton ?? a.signUpTypeButton,
      secondaryActionColor: b.secondaryActionColor ?? a.secondaryActionColor,
      systemUiOverlayStyle: b.systemUiOverlayStyle ?? a.systemUiOverlayStyle,
      pictureLogoStyle: ThemeImageStyle.merge(a.pictureLogoStyle, b.pictureLogoStyle),
      onboardingTextStyle: ExtendedTextStyle.merge(a.onboardingTextStyle, b.onboardingTextStyle),
      contentThemeOverride: b.contentThemeOverride ?? a.contentThemeOverride,
      applyToAppBar: b.applyToAppBar ?? a.applyToAppBar,
      appBarBlurredSurface: b.appBarBlurredSurface ?? a.appBarBlurredSurface,
      appBarTheme: b.appBarTheme ?? a.appBarTheme,
      watchLayout: b.watchLayout ?? a.watchLayout,
      watchActionAlignment: b.watchActionAlignment ?? a.watchActionAlignment,
      watchLogoScale: b.watchLogoScale ?? a.watchLogoScale,
      watchLogoPadding: b.watchLogoPadding ?? a.watchLogoPadding,
      watchLogoAlignment: b.watchLogoAlignment ?? a.watchLogoAlignment,
      watchGreetingMaxLines: b.watchGreetingMaxLines ?? a.watchGreetingMaxLines,
    );
  }

  static LoginModeSelectScreenStyle lerp(LoginModeSelectScreenStyle? a, LoginModeSelectScreenStyle? b, double t) {
    return LoginModeSelectScreenStyle(
      background: BackgroundStyle.lerp(a?.background, b?.background, t),
      signInTypeButton: LerpTools.lerpButtonStyleType(a?.signInTypeButton, b?.signInTypeButton, t),
      signUpTypeButton: LerpTools.lerpButtonStyleType(a?.signUpTypeButton, b?.signUpTypeButton, t),
      secondaryActionColor: Color.lerp(a?.secondaryActionColor, b?.secondaryActionColor, t),
      systemUiOverlayStyle: b?.systemUiOverlayStyle ?? a?.systemUiOverlayStyle,
      pictureLogoStyle: ThemeImageStyle.lerp(a?.pictureLogoStyle, b?.pictureLogoStyle, t),
      onboardingTextStyle: ExtendedTextStyle.lerp(a?.onboardingTextStyle, b?.onboardingTextStyle, t),
      contentThemeOverride: t < 0.5 ? a?.contentThemeOverride : b?.contentThemeOverride,
      applyToAppBar: t < 0.5 ? a?.applyToAppBar : b?.applyToAppBar,
      appBarBlurredSurface: t < 0.5 ? a?.appBarBlurredSurface : b?.appBarBlurredSurface,
      appBarTheme: AppBarTheme.lerp(a?.appBarTheme, b?.appBarTheme, t),
      watchLayout: t < 0.5 ? a?.watchLayout : b?.watchLayout,
      watchActionAlignment: t < 0.5 ? a?.watchActionAlignment : b?.watchActionAlignment,
      watchLogoScale: LerpTools.lerpDouble(a?.watchLogoScale, b?.watchLogoScale, t),
      watchLogoPadding: EdgeInsets.lerp(a?.watchLogoPadding, b?.watchLogoPadding, t),
      watchLogoAlignment: AlignmentGeometry.lerp(a?.watchLogoAlignment, b?.watchLogoAlignment, t),
      watchGreetingMaxLines: t < 0.5 ? a?.watchGreetingMaxLines : b?.watchGreetingMaxLines,
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<BackgroundStyle?>('background', background));
    properties.add(DiagnosticsProperty<ElevatedButtonStyleType?>('signInTypeButton', signInTypeButton));
    properties.add(DiagnosticsProperty<ElevatedButtonStyleType?>('signUpTypeButton', signUpTypeButton));
    properties.add(ColorProperty('secondaryActionColor', secondaryActionColor));
    properties.add(DiagnosticsProperty<SystemUiOverlayStyle?>('systemUiOverlayStyle', systemUiOverlayStyle));
    properties.add(DiagnosticsProperty<ThemeImageStyle?>('pictureLogoStyle', pictureLogoStyle));
    properties.add(DiagnosticsProperty<ExtendedTextStyle?>('onboardingTextStyle', onboardingTextStyle));
    properties.add(EnumProperty<ThemeMode?>('contentThemeOverride', contentThemeOverride));
    properties.add(DiagnosticsProperty<bool?>('applyToAppBar', applyToAppBar));
    properties.add(DiagnosticsProperty<BlurredSurfaceStyle?>('appBarBlurredSurface', appBarBlurredSurface));
    properties.add(DiagnosticsProperty<AppBarTheme?>('appBarTheme', appBarTheme));
    properties.add(EnumProperty<LoginModeSelectWatchLayout?>('watchLayout', watchLayout));
    properties.add(EnumProperty<LoginModeSelectWatchAlignment?>('watchActionAlignment', watchActionAlignment));
    properties.add(DoubleProperty('watchLogoScale', watchLogoScale));
    properties.add(DiagnosticsProperty<EdgeInsets?>('watchLogoPadding', watchLogoPadding));
    properties.add(DiagnosticsProperty<AlignmentGeometry?>('watchLogoAlignment', watchLogoAlignment));
    properties.add(IntProperty('watchGreetingMaxLines', watchGreetingMaxLines));
  }
}
