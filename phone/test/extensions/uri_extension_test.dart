import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/extensions/extensions.dart';

void main() {
  test('removeScheme strips a scheme written with slashes or a single colon, the payload as written', () {
    for (final (uri, expected) in [
      ('asset://assets/themes/app.config.json', 'assets/themes/app.config.json'),
      ('asset:assets/themes/app.config.json', 'assets/themes/app.config.json'),
      ('memory:SGVsbG8gd29ybGQ=', 'SGVsbG8gd29ybGQ='),
    ]) {
      expect(Uri.parse(uri).removeScheme().toString(), expected, reason: uri);
    }
  });
}
