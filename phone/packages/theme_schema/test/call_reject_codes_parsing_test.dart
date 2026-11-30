import 'package:test/test.dart';

import 'package:theme_schema/theme_schema.dart';

void main() {
  group('AppConfigCall.rejectCodes', () {
    test('are 402 and 499 when the theme says nothing', () {
      final codes = AppConfigCall.fromJson(const {}).rejectCodes;

      expect(codes.paymentRequired, 402);
      expect(codes.destinationNotCovered, 499);
    });

    test('are read from the theme', () {
      final codes = AppConfigCallRejectCodes.fromJson(const {'paymentRequired': 466, 'destinationNotCovered': 0});

      expect(codes.paymentRequired, 466);
      expect(codes.destinationNotCovered, 0, reason: '0 turns the reason off');
    });

    test('null reads as the default, not as off', () {
      expect(AppConfigCallRejectCodes.fromJson(const {'paymentRequired': null}).paymentRequired, 402);
    });

    test('round-trip through json', () {
      const codes = AppConfigCallRejectCodes(paymentRequired: 466, destinationNotCovered: 0);

      expect(AppConfigCallRejectCodes.fromJson(codes.toJson()), codes);
    });
  });
}
