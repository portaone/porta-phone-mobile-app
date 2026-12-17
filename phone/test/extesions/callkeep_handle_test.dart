import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/extensions/extensions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CallkeepHandleExtension maps fancy digits of a number to plain ones and keeps the rest', () {
    for (final (value, expected) in [
      ('𝟗77-28-35-02', '977-28-35-02'),
      ('123456', '123456'),
      ('𝟗3𝟡-12-𝟠4', '939-12-84'),
      ('1037790-test', '1037790-test'),
      ('12a-34#56', '12a-34#56'),
    ]) {
      expect(
        CallkeepHandle(type: CallkeepHandleType.number, value: value).normalizedValue(),
        expected,
        reason: value,
      );
    }
  });
}
