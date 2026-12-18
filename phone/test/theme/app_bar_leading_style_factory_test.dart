import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/models/models.dart';
import 'package:webtrit_phone/theme/factory/theme_data/app_bar_leading_style_factory.dart';
import 'package:webtrit_phone/theme/factory/theme_style_factory_provider.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';
import 'package:webtrit_phone/features/favorites/view/favorites_screen_styles.dart';

void main() {
  const image = ImageSource(uri: 'asset://assets/images/primary_onboarding_logo.svg');

  group('AppBarLeadingStyleFactory', () {
    test('nothing configured leaves the corner empty', () {
      expect(const AppBarLeadingStyleFactory(null).create().picture, isNull);
      expect(const AppBarLeadingStyleFactory(AppBarLeadingConfig(width: 32)).create().picture, isNull);
    });

    test('a hidden picture leaves the corner empty', () {
      const config = AppBarLeadingConfig(image: image, hidden: true);

      expect(const AppBarLeadingStyleFactory(config).create().picture, isNull);
    });

    test('a picture that cannot be opened leaves the corner empty', () {
      const config = AppBarLeadingConfig(image: ImageSource(uri: 'ftp://example.com/logo.svg'));

      expect(const AppBarLeadingStyleFactory(config).create().picture, isNull);
    });

    test('the box is read as configured', () {
      const config = AppBarLeadingConfig(
        image: image,
        width: 120,
        height: 32,
        fit: BoxFitConfig.cover,
        alignment: AlignmentConfig.center,
        padding: PaddingConfig(left: 12, top: 8, right: 16, bottom: 8),
        margin: PaddingConfig(right: 8),
        borderRadius: BorderRadiusConfig(bottomRight: 20),
        backgroundColor: '#123752',
        showTitle: false,
      );
      final style = const AppBarLeadingStyleFactory(config).create();

      expect(style.picture, isNotNull);
      expect(style.width, 120);
      expect(style.height, 32);
      expect(style.fit, BoxFit.cover);
      expect(style.alignment, Alignment.center);
      expect(style.padding, const EdgeInsets.fromLTRB(12, 8, 16, 8));
      expect(style.margin, const EdgeInsets.only(right: 8));
      expect(style.borderRadius, const BorderRadius.only(bottomRight: Radius.circular(20)));
      expect(style.backgroundColor, const Color(0xFF123752));
      expect(style.showTitle, false);
    });

    test('unset fields fall to the bar defaults', () {
      final style = const AppBarLeadingStyleFactory(AppBarLeadingConfig(image: image)).create();

      expect(style.fit, BoxFit.contain);
      expect(style.margin, const EdgeInsets.only(left: NavigationToolbar.kMiddleSpacing, right: 8));
      expect(style.borderRadius, BorderRadius.zero);
      expect(style.showTitle, true);
    });
  });

  group('the picture a page gets', () {
    ThemeStyleFactoryProvider provider({AppBarConfig? favorites}) => ThemeStyleFactoryProvider(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1A73E8)),
      widgetConfig: const ThemeWidgetConfig(
        bar: BarWidgetConfig(
          appBarConfig: AppBarConfig(leading: AppBarLeadingConfig(image: image, width: 32)),
        ),
      ),
      pageConfig: ThemePageConfig(favorites: FavoritesPageConfig(appBarStyle: favorites)),
      seedThemeData: ThemeData.light(),
    );

    AppBarLeadingStyle? favoritesOf(ThemeStyleFactoryProvider p) =>
        p.createThemeExtensions().whereType<FavoritesScreenStyles>().single.primary?.appBarLeading;

    test('the global picture is on the theme for every bar', () {
      final global = provider().createThemeExtensions().whereType<AppBarLeadingStyle>().single;

      expect(global.picture, isNotNull);
      expect(global.width, 32);
    });

    test('a page without a bar override leaves the global picture to stand', () {
      expect(favoritesOf(provider()), isNull);
    });

    test('a page override changes its own fields over the global picture', () {
      final page = favoritesOf(provider(favorites: const AppBarConfig(leading: AppBarLeadingConfig(width: 48))));

      expect(page?.picture, isNotNull);
      expect(page?.width, 48);
    });

    test('a page hides the global picture', () {
      final page = favoritesOf(provider(favorites: const AppBarConfig(leading: AppBarLeadingConfig(hidden: true))));

      expect(page, isNotNull);
      expect(page?.picture, isNull);
    });
  });
}
