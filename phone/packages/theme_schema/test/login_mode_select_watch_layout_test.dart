import 'package:test/test.dart';

import 'package:theme_schema/theme_schema.dart';

void main() {
  LoginModeSelectWatchConfig watch(Map<String, Object?> json) =>
      LoginModeSelectPageConfig.fromJson({'watch': json}).watch;

  test('a page config that says nothing keeps the brand first, its action on the bottom', () {
    final config = LoginModeSelectPageConfig.fromJson(const {});

    expect(config.watch.layout, LoginModeSelectWatchLayout.brandFirst);
    expect(config.watch.actionAlignment, LoginModeSelectWatchAlignment.bottom);
  });

  group('LoginModeSelectWatchConfig.layout', () {
    test('a theme that names an arrangement gets it', () {
      expect(watch({'layout': 'brandFirst'}).layout, LoginModeSelectWatchLayout.brandFirst);
      expect(watch({'layout': 'actionFirst'}).layout, LoginModeSelectWatchLayout.actionFirst);
    });

    test('and one written for a newer app still opens', () {
      expect(watch({'layout': 'something-this-build-never-heard-of'}).layout, LoginModeSelectWatchLayout.brandFirst);
    });
  });

  group('LoginModeSelectWatchConfig.actionAlignment', () {
    test('a theme that names one gets it', () {
      expect(watch({'actionAlignment': 'top'}).actionAlignment, LoginModeSelectWatchAlignment.top);
      expect(watch({'actionAlignment': 'bottom'}).actionAlignment, LoginModeSelectWatchAlignment.bottom);
    });

    test('and one written for a newer app still opens', () {
      expect(watch({'actionAlignment': 'middle'}).actionAlignment, LoginModeSelectWatchAlignment.bottom);
    });
  });

  test('the watch block round-trips through toJson/fromJson', () {
    const original = LoginModeSelectPageConfig(
      watch: LoginModeSelectWatchConfig(
        layout: LoginModeSelectWatchLayout.actionFirst,
        actionAlignment: LoginModeSelectWatchAlignment.top,
      ),
    );

    final json = original.toJson();
    expect(json['watch'], {'layout': 'actionFirst', 'actionAlignment': 'top'});
    final restored = LoginModeSelectPageConfig.fromJson(json).watch;
    expect(restored.layout, LoginModeSelectWatchLayout.actionFirst);
    expect(restored.actionAlignment, LoginModeSelectWatchAlignment.top);
  });
}
