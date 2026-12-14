import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';

import 'package:webtrit_phone/data/app_info.dart';

void main() {
  group('AppInfo.parseAppVersion', () {
    test('reads a release with its build number', () {
      expect(AppInfo.parseAppVersion('version: 0.0.0+0\napp_version: 1.22.0+1\n'), Version.parse('1.22.0+1'));
    });

    test('reads a release without a build number', () {
      expect(AppInfo.parseAppVersion('app_version: 1.9.1\n'), Version(1, 9, 1));
    });

    test('keeps the canary suffix of a canary build', () {
      final canary = AppInfo.parseAppVersion('app_version: 1.23.0-canary.2\n');

      expect(canary.toString(), '1.23.0-canary.2');
      expect(canary < Version(1, 23, 0), isTrue);
      expect(canary > Version.parse('1.22.0+1'), isTrue);
      expect(canary > AppInfo.parseAppVersion('app_version: 1.23.0-canary.1\n'), isTrue);
    });

    test('answers none when the key is absent', () {
      expect(AppInfo.parseAppVersion('name: webtrit_phone\nversion: 0.0.0+0\n'), Version.none);
    });
  });
}
