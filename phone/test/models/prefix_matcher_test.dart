import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/caller_id_settings.dart';

void main() {
  // A country is picked for one dial code: carried over to another code it
  // would show that other code as a country which does not have it.
  test('PrefixMatcher.copyWith keeps the country only while the dial code stays', () {
    final canada = PrefixMatcher('+1', '100', country: 'CA');
    final cases = <(String, PrefixMatcher, PrefixMatcher)>[
      (
        'keeps the country with a new number',
        canada.copyWith(number: '200'),
        PrefixMatcher('+1', '200', country: 'CA'),
      ),
      ('keeps the country with the same dial code', canada.copyWith(prefix: '+1'), canada),
      ('drops the country with a new dial code', canada.copyWith(prefix: '+44'), PrefixMatcher('+44', '100')),
      (
        'takes the country that comes with a new dial code',
        canada.copyWith(prefix: '+44', country: 'GB'),
        PrefixMatcher('+44', '100', country: 'GB'),
      ),
    ];
    for (final (reason, actual, expected) in cases) {
      expect(actual, expected, reason: reason);
    }
  });
}
