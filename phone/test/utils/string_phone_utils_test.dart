import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/utils/string_phone_utils.dart';

void main() {
  group('isTollFreePhone', () {
    test('a North American toll-free number is one, with or without the plus', () {
      for (final number in ['+18005550100', '+18885550100', '+18335550100', '18445550100']) {
        expect(number.isTollFreePhone, isTrue, reason: number);
      }
    });

    test('a toll-free number of another country is one too', () {
      expect('+448001111111'.isTollFreePhone, isTrue);
    });

    test('a geographic or mobile number is not', () {
      for (final number in ['+12025550101', '+19404061171', '+380441234567', '+447911123456']) {
        expect(number.isTollFreePhone, isFalse, reason: number);
      }
    });

    test('what is not a phone number is not', () {
      for (final number in ['', 'abc', '123', '+']) {
        expect(number.isTollFreePhone, isFalse, reason: number);
      }
    });
  });
}
