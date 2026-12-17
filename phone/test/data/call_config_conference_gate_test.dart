import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

import '../helpers/feature_access_factories.dart';

CallCapabilitiesConfig _capabilitiesFor(WebtritSystemInfo? systemInfo) {
  return CallMapper.map(createMockAppConfig(), const FeatureOverrides(), systemInfo).capabilities;
}

void main() {
  test('conference is on only where the deployment advertises the capability', () {
    for (final (systemInfo, enabled, why) in [
      (systemInfoWithSupported([kConferenceFeatureFlag]), true, 'the capability advertised'),
      (systemInfoWithSupported([kSipPresenceFeatureFlag]), false, 'other capabilities only'),
      (systemInfoWithSupported(const []), false, 'nothing advertised'),
      (null, false, 'no system info fetched yet'),
    ]) {
      expect(_capabilitiesFor(systemInfo).isConferenceEnabled, enabled, reason: why);
    }
  });

  test('conference rejoin is on only from the core that has the request', () {
    // An older core closes the socket on the request.
    for (final (systemInfo, conference, rejoin, why) in [
      (systemInfoWithSupported([kConferenceFeatureFlag], coreVersion: Version(1, 0, 0)), true, true, 'a new core'),
      (systemInfoWithSupported([kConferenceFeatureFlag], coreVersion: Version(0, 38, 3)), true, false, 'an older core'),
      (null, false, false, 'no system info fetched yet'),
    ]) {
      final capabilities = _capabilitiesFor(systemInfo);

      expect(capabilities.isConferenceEnabled, conference, reason: why);
      expect(capabilities.isConferenceRejoinEnabled, rejoin, reason: why);
    }
  });
}
