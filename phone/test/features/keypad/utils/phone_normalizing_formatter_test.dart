import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/keypad/utils/utils.dart';

TextEditingValue _val(String text, {int? base, int? extent}) {
  final b = base ?? text.length;
  final e = extent ?? b;
  return TextEditingValue(
    text: text,
    selection: TextSelection(baseOffset: b, extentOffset: e),
  );
}

void main() {
  final formatter = PhoneNormalizingFormatter();

  TextEditingValue format(TextEditingValue newValue) => formatter.formatEditUpdate(TextEditingValue.empty, newValue);

  group('PhoneNormalizingFormatter.sanitize', () {
    test('keeps what can be dialled and drops everything else', () {
      const cases = <String, String>{
        '+380671234567': '+380671234567',
        '*21#': '*21#',
        '+380 (67) 123-45-67': '+380671234567',
        '*"{': '*',
        'abc123': '123',
        // Mathematical bold digits are read as plain digits.
        '\u{1D7CF}\u{1D7D0}\u{1D7D1}': '123',
        'abc!@\$': '',
      };
      cases.forEach((input, expected) => expect(PhoneNormalizingFormatter.sanitize(input), expected, reason: input));
    });
  });

  group('PhoneNormalizingFormatter.formatEditUpdate', () {
    test('returns newValue unchanged when no sanitization needed', () {
      final value = _val('+380671234567');
      expect(format(value), value);
    });

    test('cursor moves to end when characters before it are removed', () {
      // Input: '1 2 3', cursor after the space at index 2 → '12', cursor at 2
      final result = format(_val('1 2 3', base: 2));
      expect(result.text, '123');
      expect(result.selection.baseOffset, 1); // only '1' before the space
    });

    test('cursor stays in place when only trailing chars are removed', () {
      // Input: '123abc', cursor at 3 (after '3')
      final result = format(_val('123abc', base: 3));
      expect(result.text, '123');
      expect(result.selection.baseOffset, 3);
    });

    test('preserves selection range (base != extent)', () {
      // Input: '1 2 3', select from 0 to 3 (covers '1 2')
      final result = format(_val('1 2 3', base: 0, extent: 3));
      expect(result.text, '123');
      expect(result.selection.baseOffset, 0);
      expect(result.selection.extentOffset, 2); // '1 2' → '12'
    });

    test('collapses selection when both offsets map to same position', () {
      final result = format(_val('  123', base: 0, extent: 2));
      expect(result.text, '123');
      expect(result.selection.baseOffset, 0);
      expect(result.selection.extentOffset, 0);
    });
  });
}
