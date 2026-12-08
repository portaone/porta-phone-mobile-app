import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

import '../helpers/feature_access_factories.dart';

/// A call pulled while the other device held it is held from this one only
/// where the gateway resumes such a call: its SIP plugin does from 0.0.11 on,
/// and an older one would leave the far end on hold for good.
void main() {
  CallCapabilitiesConfig capabilitiesFor(WebtritSystemInfo? systemInfo) =>
      CallMapper.map(createMockAppConfig(), const FeatureOverrides(), systemInfo).capabilities;

  WebtritSystemInfo systemInfoWithJanus(JanusInfo? janus) {
    final systemInfo = systemInfoWithSupported(const []);
    when(() => systemInfo.janus).thenReturn(janus);
    return systemInfo;
  }

  JanusInfo janusWithSip(String? version) => JanusInfo(
    version: '1.4.6',
    plugins: Plugins(sip: SipVersion(version: version)),
  );

  for (final version in ['0.0.11', '0.0.12', '0.1.0', '1.0.0']) {
    test('is on with SIP plugin $version', () {
      expect(capabilitiesFor(systemInfoWithJanus(janusWithSip(version))).isHoldAfterPullEnabled, isTrue);
    });
  }

  for (final version in ['0.0.10', '0.0.9', 'unknown', null]) {
    test('is off with SIP plugin $version', () {
      expect(capabilitiesFor(systemInfoWithJanus(janusWithSip(version))).isHoldAfterPullEnabled, isFalse);
    });
  }

  test('is off where the system info names no SIP plugin or no gateway', () {
    expect(capabilitiesFor(systemInfoWithJanus(JanusInfo(version: '1.4.6'))).isHoldAfterPullEnabled, isFalse);
    expect(capabilitiesFor(systemInfoWithJanus(null)).isHoldAfterPullEnabled, isFalse);
  });

  test('is off before any system info has been fetched, and by default', () {
    expect(capabilitiesFor(null).isHoldAfterPullEnabled, isFalse);
    expect(const CallCapabilitiesConfig().isHoldAfterPullEnabled, isFalse);
  });
}
