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

  test('an address for a log line has no query and no fragment', () {
    for (final (url, expected) in [
      ('https://page.example.com/a/b?token=t#x', 'https://page.example.com/a/b'),
      ('https://page.example.com/#access_token=t', 'https://page.example.com/'),
      ('https://page.example.com/a', 'https://page.example.com/a'),
      ('', ''),
      (null, null),
    ]) {
      expect(urlForLog(url), expected, reason: '$url');
    }
  });
}
