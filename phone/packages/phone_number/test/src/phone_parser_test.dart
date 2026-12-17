import 'package:flutter_test/flutter_test.dart';

import 'package:phone_number/src/phone_parser.dart';

void main() {
  group('phone parser', () {
    test('replaces look-alike digits with plain ones', () {
      // Mathematical bold digits, as they arrive when a number is copied out of
      // a chat or a styled web page.
      expect(PhoneParser.normalize('\u{1D7D7}\u{1D7CF}\u{1D7D0}'), equals('912'));
      // Monospace and double-struck digits, from the same styled-text families.
      expect(PhoneParser.normalize('\u{1D7F6}\u{1D7E2}\u{1D7EB}'), equals('009'));
    });

    test('keeps plain digits and everything it is not meant to replace', () {
      // Stripping the punctuation people type is the dialer's job
      // (PhoneNormalizingFormatter.sanitize), not this one's.
      for (final number in ['+380671234567', '*000#', '+380 (67) 123 45 67', '67 123-45-67', '']) {
        expect(PhoneParser.normalize(number), equals(number));
      }
    });
  });
}
