import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/models/models.dart';
import 'package:webtrit_phone/extensions/status_colors.dart';
import 'package:webtrit_phone/theme/factory/theme_style_factory_provider.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';

/// The colours every checked status is said in: on the Diagnostic screen and
/// beside the connection status. They are a group of their own in the theme,
/// `statuses.issueStatuses`, so a deployment sets them without borrowing the
/// colours of another widget.
void main() {
  ThemeData themeOf(ThemeWidgetConfig widget) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF1A73E8));
    final extensions = ThemeStyleFactoryProvider(
      colorScheme: scheme,
      widgetConfig: widget,
      pageConfig: const ThemePageConfig(),
      seedThemeData: ThemeData.light(),
    ).createThemeExtensions();
    return ThemeData(colorScheme: scheme, extensions: extensions);
  }

  test('a theme that names the status colours is drawn in them', () {
    final theme = themeOf(
      const ThemeWidgetConfig(
        statuses: StatusesWidgetConfig(
          issueStatuses: IssueStatusesWidgetConfig(
            ok: '#010203',
            warning: '#040506',
            error: '#070809',
            info: '#0A0B0C',
          ),
        ),
      ),
    );

    expect(theme.statusOk, const Color(0xFF010203));
    expect(theme.statusWarning, const Color(0xFF040506));
    expect(theme.statusError, const Color(0xFF070809));
    expect(theme.statusInfo, const Color(0xFF0A0B0C));
  });

  test('a theme written before the group has the stock colours', () {
    final theme = themeOf(ThemeWidgetConfig.fromJson(const {}));

    expect(theme.statusOk, const Color(0xFF75B943));
    expect(theme.statusWarning, const Color(0xFFF95A14));
    expect(theme.statusError, const Color(0xFFE74C3C));
  });

  test('a theme with no status style at all falls back to its colour scheme', () {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF1A73E8));
    final theme = ThemeData(colorScheme: scheme);

    expect(theme.extension<IssueStatusStyles>(), isNull);
    expect(theme.statusOk, scheme.tertiary);
    expect(theme.statusError, scheme.error);
  });

  for (final appearance in ['light', 'dark']) {
    test('$appearance: the stock theme names the group, and its error is the red of the scheme', () {
      Map<String, dynamic> objectAt(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
      final raw = objectAt('assets/themes/original.widget.$appearance.config.json');
      final statuses = (raw['statuses'] as Map<String, dynamic>)['issueStatuses'] as Map<String, dynamic>?;
      final scheme = ColorSchemeConfig.fromJson(objectAt('assets/themes/original.color_scheme.$appearance.config.json'))
          .colorSchemeOverride;

      expect(statuses, isNotNull);
      expect((statuses!['error'] as String).toUpperCase(), scheme.error?.toUpperCase());
    });
  }
}
