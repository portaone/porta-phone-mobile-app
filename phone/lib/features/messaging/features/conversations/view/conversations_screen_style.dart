import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/blurred_surface.dart';

class ConversationsScreenStyle extends BaseScreenStyle with Diagnosticable {
  const ConversationsScreenStyle({
    super.background,
    super.appBarBlurredSurface,
    super.appBarTheme,
    super.appBarLeading,
    this.contentThemeOverride,
    this.applyToAppBar,
  });

  final ThemeMode? contentThemeOverride;
  final bool? applyToAppBar;

  ConversationsScreenStyle copyWith({
    BackgroundStyle? background,
    BlurredSurfaceStyle? appBarBlurredSurface,
    AppBarTheme? appBarTheme,
    AppBarLeadingStyle? appBarLeading,
    ThemeMode? contentThemeOverride,
    bool? applyToAppBar,
  }) {
    return ConversationsScreenStyle(
      background: background ?? this.background,
      appBarBlurredSurface: appBarBlurredSurface ?? this.appBarBlurredSurface,
      appBarTheme: appBarTheme ?? this.appBarTheme,
      appBarLeading: appBarLeading ?? this.appBarLeading,
      contentThemeOverride: contentThemeOverride ?? this.contentThemeOverride,
      applyToAppBar: applyToAppBar ?? this.applyToAppBar,
    );
  }

  static ConversationsScreenStyle merge(ConversationsScreenStyle? a, ConversationsScreenStyle? b) {
    if (a == null) return b ?? const ConversationsScreenStyle();
    if (b == null) return a;

    return ConversationsScreenStyle(
      background: b.background ?? a.background,
      appBarBlurredSurface: BlurredSurfaceStyle.merge(a.appBarBlurredSurface, b.appBarBlurredSurface),
      appBarTheme: b.appBarTheme ?? a.appBarTheme,
      appBarLeading: b.appBarLeading ?? a.appBarLeading,
      contentThemeOverride: b.contentThemeOverride ?? a.contentThemeOverride,
      applyToAppBar: b.applyToAppBar ?? a.applyToAppBar,
    );
  }

  static ConversationsScreenStyle lerp(ConversationsScreenStyle? a, ConversationsScreenStyle? b, double t) {
    return ConversationsScreenStyle(
      background: BaseScreenStyle.lerp(a?.background, b?.background, t),
      appBarBlurredSurface: BlurredSurfaceStyle.lerp(a?.appBarBlurredSurface, b?.appBarBlurredSurface, t),
      appBarTheme: AppBarTheme.lerp(a?.appBarTheme, b?.appBarTheme, t),
      appBarLeading: t < 0.5 ? a?.appBarLeading : b?.appBarLeading,
      contentThemeOverride: t < 0.5 ? a?.contentThemeOverride : b?.contentThemeOverride,
      applyToAppBar: t < 0.5 ? a?.applyToAppBar : b?.applyToAppBar,
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DiagnosticsProperty<BackgroundStyle?>('background', background))
      ..add(EnumProperty<ThemeMode?>('contentThemeOverride', contentThemeOverride))
      ..add(DiagnosticsProperty<bool?>('applyToAppBar', applyToAppBar));
  }
}
