import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:webtrit_phone_tools/src/utils/phone_version.dart';

void main() {
  late Directory checkout;

  setUp(() {
    checkout = Directory.systemTemp.createTempSync('phone_version_test_');
  });

  tearDown(() => checkout.deleteSync(recursive: true));

  void writePubspec(String content) {
    File(p.join(checkout.path, 'pubspec.yaml')).writeAsStringSync(content);
  }

  test('reads app_version and drops the build number', () {
    const versions = {
      '1.16.5+3': '1.16.5',
      // A canary build names its canary version, not the release it leads to.
      '1.23.0-canary.2': '1.23.0-canary.2',
    };

    for (final MapEntry(key: written, value: read) in versions.entries) {
      writePubspec('''
name: webtrit_phone
version: 0.0.0+0000000
app_version: $written
''');

      expect(readPhoneVersion(checkout.path), read, reason: written);
    }
  });

  test('reads nothing when there is no phone version to read', () {
    const pubspecs = {
      // The standard version field is not the phone version.
      'only the standard version': 'name: webtrit_phone\nversion: 1.2.3+4\n',
      'an empty app_version': 'name: webtrit_phone\napp_version: ""\n',
      'a pubspec that cannot be parsed': 'name: webtrit_phone\n  app_version: "1.16.5"\n\t- broken\n',
      'a pubspec that is not a mapping': '- webtrit_phone\n- 1.16.5\n',
    };

    for (final MapEntry(key: description, value: content) in pubspecs.entries) {
      writePubspec(content);
      expect(readPhoneVersion(checkout.path), isNull, reason: description);
    }

    expect(readPhoneVersion(p.join(checkout.path, 'no-such-checkout')), isNull, reason: 'no directory');
    File(p.join(checkout.path, 'pubspec.yaml')).deleteSync();
    expect(readPhoneVersion(checkout.path), isNull, reason: 'no pubspec');
  });
}
