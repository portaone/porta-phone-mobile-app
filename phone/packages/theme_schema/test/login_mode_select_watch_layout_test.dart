import 'package:test/test.dart';

import 'package:theme_schema/theme_schema.dart';

void main() {
  LoginModeSelectWatchConfig watch(Map<String, Object?> json) =>
      LoginModeSelectPageConfig.fromJson({'watch': json}).watch;

  test('a layout or an action alignment written for a newer app still opens', () {
    expect(watch({'layout': 'something-this-build-never-heard-of'}).layout, LoginModeSelectWatchLayout.brandFirst);
    expect(watch({'actionAlignment': 'middle'}).actionAlignment, LoginModeSelectWatchAlignment.bottom);
  });
}
