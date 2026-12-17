import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/extensions/caller_id_settings.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  test('CallerIdSettingsX.resolveFromNumber picks the longest matching prefix, the default otherwise', () {
    for (final (settings, number, expected, why) in [
      (const CallerIdSettings(), '+12345', null, 'empty settings'),
      (const CallerIdSettings(defaultNumber: '500'), '+12345', '500', 'no matcher applies'),
      (
        CallerIdSettings(defaultNumber: '500', matchers: [PrefixMatcher('+1', '100')]),
        '+12345',
        '100',
        'a matched number over defaultNumber',
      ),
      (
        CallerIdSettings(matchers: [PrefixMatcher('+1', '100'), PrefixMatcher('+1268', '268')]),
        '+126812345678',
        '268',
        'the longest-prefix match',
      ),
      (
        CallerIdSettings(defaultNumber: '500', matchers: [PrefixMatcher('+44', '440')]),
        '+12345',
        '500',
        'defaultNumber when no matcher matches',
      ),
      // matcher without +, destination with +
      (CallerIdSettings(matchers: [PrefixMatcher('1268', '268')]), '+126812345678', '268', 'plus sign normalised'),
    ]) {
      expect(settings.resolveFromNumber(number), expected, reason: why);
    }
  });
}
