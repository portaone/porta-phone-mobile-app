import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/extension/extension.dart';

import '../../models/models.dart';
import '../theme_style_factory.dart';

class ElevatedButtonStyleFactory implements ThemeStyleFactory<ElevatedButtonStyles> {
  ElevatedButtonStyleFactory(this.colors, this.config, this.defaultFontFamily);

  final ColorScheme colors;
  final ButtonStyleConfig? config;
  final String? defaultFontFamily;

  @override
  ElevatedButtonStyles create() {
    return ElevatedButtonStyles(
      primary: _primary(),
      neutral: ElevatedButton.styleFrom(
        foregroundColor: colors.onSurface,
        backgroundColor: colors.surface,
      ).copyWith(elevation: WidgetStateProperty.all(0.0)),
      primaryOnDark: ElevatedButton.styleFrom(
        foregroundColor: colors.onPrimary,
        backgroundColor: colors.primary,
        disabledForegroundColor: colors.onPrimary.withValues(alpha: 0.5),
        disabledBackgroundColor: colors.primary.withValues(alpha: 0.5),
      ).copyWith(elevation: WidgetStateProperty.all(0.0)),
      neutralOnDark: ElevatedButton.styleFrom(
        foregroundColor: colors.onSurface,
        backgroundColor: colors.surface,
        disabledForegroundColor: colors.onSurface.withValues(alpha: 0.5),
        disabledBackgroundColor: colors.surface.withValues(alpha: 0.5),
      ).copyWith(elevation: WidgetStateProperty.all(0.0)),
    );
  }

  /// The palette, with every value the theme names in its place.
  ///
  /// A style is merged property by property, and a colour property answers for
  /// all states at once. The colours are therefore chosen state by state here:
  /// a theme that names the resting colour alone keeps the disabled one of the
  /// palette.
  ButtonStyle _primary() {
    final config = this.config;
    final palette = ElevatedButton.styleFrom(
      foregroundColor: config?.foregroundColor?.toColor() ?? colors.onPrimary,
      backgroundColor: config?.backgroundColor?.toColor() ?? colors.primary,
      disabledForegroundColor:
          config?.disabledForegroundColor?.toColor() ?? colors.onPrimaryContainer.withValues(alpha: 0.38),
      disabledBackgroundColor:
          config?.disabledBackgroundColor?.toColor() ?? colors.onPrimaryContainer.withValues(alpha: 0.12),
    ).copyWith(elevation: WidgetStateProperty.all(0.0));
    if (config == null) return palette;

    return config
        .toButtonStyle(defaultFontFamily: defaultFontFamily)
        .copyWith(backgroundColor: palette.backgroundColor, foregroundColor: palette.foregroundColor)
        .merge(palette);
  }
}
