import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:theme_schema/models/models.dart';
import 'package:webtrit_phone/theme/factory/styles/elevated_button_style_factory.dart';

void main() {
  final colors = ColorScheme.fromSeed(seedColor: const Color(0xFF1A73E8));
  const disabled = {WidgetState.disabled};
  const resting = <WidgetState>{};

  ButtonStyle primary([ButtonStyleConfig? config]) =>
      ElevatedButtonStyleFactory(colors, config, null).create().primary!;

  test('a button the theme says nothing about takes the palette', () {
    final style = primary();

    expect(style.backgroundColor!.resolve(resting), colors.primary);
    expect(style.foregroundColor!.resolve(resting), colors.onPrimary);
    expect(style.backgroundColor!.resolve(disabled), colors.onPrimaryContainer.withValues(alpha: 0.12));
    expect(style.foregroundColor!.resolve(disabled), colors.onPrimaryContainer.withValues(alpha: 0.38));
    expect(style.elevation!.resolve(resting), 0);
  });

  test('every value the theme names is drawn', () {
    final style = primary(
      const ButtonStyleConfig(
        backgroundColor: '#112233',
        foregroundColor: '#445566',
        disabledBackgroundColor: '#778899',
        disabledForegroundColor: '#AABBCC',
        overlayColor: '#DDEEFF',
        elevation: 3,
        shape: ShapeBorderConfig(type: 'stadium'),
      ),
    );

    expect(style.backgroundColor!.resolve(resting), const Color(0xFF112233));
    expect(style.foregroundColor!.resolve(resting), const Color(0xFF445566));
    expect(style.backgroundColor!.resolve(disabled), const Color(0xFF778899));
    expect(style.foregroundColor!.resolve(disabled), const Color(0xFFAABBCC));
    expect(style.overlayColor!.resolve({WidgetState.pressed}), const Color(0xFFDDEEFF));
    expect(style.elevation!.resolve(resting), 3);
    expect(style.shape!.resolve(resting), const StadiumBorder());
  });

  // Styles are merged property by property, not state by state: a theme that
  // names the resting colour alone must not leave the disabled button without
  // one.
  test('a colour left unset in one state keeps the palette there', () {
    final style = primary(const ButtonStyleConfig(backgroundColor: '#112233', disabledForegroundColor: '#AABBCC'));

    expect(style.backgroundColor!.resolve(resting), const Color(0xFF112233));
    expect(style.backgroundColor!.resolve(disabled), colors.onPrimaryContainer.withValues(alpha: 0.12));
    expect(style.foregroundColor!.resolve(resting), colors.onPrimary);
    expect(style.foregroundColor!.resolve(disabled), const Color(0xFFAABBCC));
  });
}
