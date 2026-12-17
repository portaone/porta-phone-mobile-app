import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';
import 'package:webtrit_phone/utils/version_utils.dart';

void main() {
  group('tryParseVersion', () {
    test('parses a valid semver string', () {
      expect(tryParseVersion('1.5.0'), Version(1, 5, 0));
      expect(tryParseVersion('1.5.0-alpha.1'), Version(1, 5, 0, pre: 'alpha.1'));
    });

    test('returns null for null, empty, malformed and non-String values', () {
      for (final value in <Object?>[null, '', 'not-a-version', '1.x', 123, const {}]) {
        expect(tryParseVersion(value), isNull, reason: '$value');
      }
    });
  });
}
