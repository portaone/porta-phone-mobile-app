import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';
import 'package:webtrit_phone/models/models.dart';

WebtritSystemInfo _systemInfo({Version? minSupportedAppVersion}) {
  return WebtritSystemInfo(
    core: CoreInfo(version: Version(1, 0, 0)),
    postgres: PostgresInfo(),
    minSupportedAppVersion: minSupportedAppVersion,
  );
}

void main() {
  test('WebtritSystemInfo.isAppVersionSupported', () {
    final cases = <(String, Version?, Version, bool)>[
      ('no minimum declared', null, Version(1, 0, 0), true),
      ('no minimum declared, old app', null, Version(0, 1, 0), true),
      ('debug/sideload builds reporting 0.0.0', Version(2, 0, 0), Version(0, 0, 0), true),
      ('just below the minimum', Version(1, 5, 0), Version(1, 4, 9), false),
      ('well below the minimum', Version(1, 5, 0), Version(1, 0, 0), false),
      ('equal to the minimum', Version(1, 5, 0), Version(1, 5, 0), true),
      ('just above the minimum', Version(1, 5, 0), Version(1, 5, 1), true),
      ('well above the minimum', Version(1, 5, 0), Version(2, 0, 0), true),
    ];
    for (final (reason, minimum, app, expected) in cases) {
      expect(_systemInfo(minSupportedAppVersion: minimum).isAppVersionSupported(app), expected, reason: reason);
    }
  });
}
