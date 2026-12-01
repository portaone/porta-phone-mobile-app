import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/models/models.dart';
import 'package:webtrit_phone/theme/factory/styles/login_mode_select_screen_style_factory.dart';

/// Which colour an action that sits on the landing's page gets. The greeting
/// is not always a guide: on a plate of its own its colour answers the plate.
void main() {
  final colors = ColorScheme.fromSeed(seedColor: Colors.blue);

  Color secondaryActionColor(LoginModeSelectPageConfig config) {
    return LoginModeSelectScreenStyleFactory(config, colors, null).create().primary!.secondaryActionColor!;
  }

  const white = TextStyleConfig(color: '#FFFFFF');
  const whiteOnPlate = TextStyleConfig(color: '#FFFFFF', backgroundColor: '#CC123752', backgroundBorderRadius: 8);
  const whiteOnBareColor = TextStyleConfig(color: '#FFFFFF', backgroundColor: '#CC123752');

  test('without a plate the greeting colour is the one set against the page', () {
    expect(secondaryActionColor(const LoginModeSelectPageConfig(greetingTextStyle: white)), const Color(0xFFFFFFFF));
  });

  test('with no greeting style it is the default greeting colour', () {
    expect(secondaryActionColor(const LoginModeSelectPageConfig()), colors.onPrimary);
  });

  for (final greeting in [whiteOnPlate, whiteOnBareColor]) {
    test('on a plate it answers a light page, not the plate', () {
      final color = secondaryActionColor(
        LoginModeSelectPageConfig(
          greetingTextStyle: greeting,
          background: const PageBackground.solid(color: '#FFFFFF'),
        ),
      );
      expect(color, colors.onSurface);
    });

    test('on a plate it answers a dark page, not the plate', () {
      final color = secondaryActionColor(
        LoginModeSelectPageConfig(
          greetingTextStyle: greeting,
          background: const PageBackground.solid(color: '#101418'),
        ),
      );
      expect(color, colors.surface);
    });
  }

  test('on a plate over an image it is the colour for the page', () {
    final color = secondaryActionColor(
      const LoginModeSelectPageConfig(
        greetingTextStyle: whiteOnPlate,
        background: PageBackground.image(imageUrl: 'https://example.com/a.png'),
      ),
    );
    expect(color, colors.onPrimary);
  });

  group('the watch arrangement', () {
    LoginModeSelectWatchLayout? watchLayout(LoginModeSelectPageConfig? config) {
      return LoginModeSelectScreenStyleFactory(config, colors, null).create().primary!.watchLayout;
    }

    test('is the one the theme names', () {
      const config = LoginModeSelectPageConfig(
        watch: LoginModeSelectWatchConfig(layout: LoginModeSelectWatchLayout.actionFirst),
      );
      expect(watchLayout(config), LoginModeSelectWatchLayout.actionFirst);
    });

    test('is the brand first for a theme that names none', () {
      expect(watchLayout(const LoginModeSelectPageConfig()), LoginModeSelectWatchLayout.brandFirst);
    });

    test('says nothing without a page config', () {
      expect(watchLayout(null), isNull);
    });
  });

  test('the watch action alignment is the one the theme names', () {
    const config = LoginModeSelectPageConfig(
      watch: LoginModeSelectWatchConfig(actionAlignment: LoginModeSelectWatchAlignment.top),
    );
    final style = LoginModeSelectScreenStyleFactory(config, colors, null).create().primary!;
    expect(style.watchActionAlignment, LoginModeSelectWatchAlignment.top);
  });

  test('the watch logo render is the one the theme names', () {
    const config = LoginModeSelectPageConfig(
      watch: LoginModeSelectWatchConfig(
        logoRender: ImageRenderSpec(
          scale: 1.5,
          padding: PaddingConfig(top: 4, bottom: 8),
          alignment: AlignmentConfig.centerLeft,
        ),
      ),
    );
    final style = LoginModeSelectScreenStyleFactory(config, colors, null).create().primary!;
    expect(style.watchLogoScale, 1.5);
    expect(style.watchLogoPadding, const EdgeInsets.only(top: 4, bottom: 8));
    expect(style.watchLogoAlignment, Alignment.centerLeft);
  });

  test('the cap on the watch greeting is the one the theme names, none without it', () {
    const config = LoginModeSelectPageConfig(watch: LoginModeSelectWatchConfig(greetingMaxLines: 3));
    expect(LoginModeSelectScreenStyleFactory(config, colors, null).create().primary!.watchGreetingMaxLines, 3);
    expect(
      LoginModeSelectScreenStyleFactory(
        const LoginModeSelectPageConfig(),
        colors,
        null,
      ).create().primary!.watchGreetingMaxLines,
      isNull,
    );
  });
}
