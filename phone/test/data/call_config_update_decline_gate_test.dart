import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

import '../helpers/feature_access_factories.dart';

/// The refusal of an update goes only to a core that names the request
/// (`core.decline_update` of the system info): one without it closes the
/// signaling on a request it does not know.
void main() {
  CallCapabilitiesConfig capabilitiesFor(WebtritSystemInfo? systemInfo) =>
      CallMapper.map(createMockAppConfig(), const FeatureOverrides(), systemInfo).capabilities;

  WebtritSystemInfo systemInfoWithCore(CoreInfo core) {
    final systemInfo = systemInfoWithSupported(const []);
    when(() => systemInfo.core).thenReturn(core);
    return systemInfo;
  }

  test('is on where the core names the request', () {
    final info = systemInfoWithCore(CoreInfo(version: Version(1, 0, 0), declineUpdate: true));
    expect(capabilitiesFor(info).isUpdateDeclineEnabled, isTrue);
  });

  test('is off on a core that does not name it, whatever its version', () {
    final info = systemInfoWithCore(CoreInfo(version: Version(99, 0, 0)));
    expect(capabilitiesFor(info).isUpdateDeclineEnabled, isFalse);
  });

  test('is off before any system info has been fetched, and by default', () {
    expect(capabilitiesFor(null).isUpdateDeclineEnabled, isFalse);
    expect(const CallCapabilitiesConfig().isUpdateDeclineEnabled, isFalse);
  });
}
