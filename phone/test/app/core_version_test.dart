import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';
import 'package:webtrit_phone/models/system_info/components/core_info.dart';

void main() {
  late final VersionConstraint versionConstraint;

  setUpAll(() {
    versionConstraint = VersionConstraint.parse('>=0.1.0-alpha <0.2.0');
  });

  test('verify', () {
    expect(CoreInfo(version: Version(0, 1, 0)).verifyVersion(versionConstraint), true);
    expect(CoreInfo(version: Version(0, 1, 0, build: '1')).verifyVersion(versionConstraint), true);
    expect(CoreInfo(version: Version(0, 1, 0, pre: 'alpha')).verifyVersion(versionConstraint), true);
    expect(CoreInfo(version: Version(0, 1, 0, pre: 'alpha.1')).verifyVersion(versionConstraint), true);
    expect(CoreInfo(version: Version(0, 1, 0, pre: 'beta.1')).verifyVersion(versionConstraint), true);
    expect(CoreInfo(version: Version(0, 1, 5)).verifyVersion(versionConstraint), true);
    expect(CoreInfo(version: Version(0, 0, 0)).verifyVersion(versionConstraint), false);
    expect(CoreInfo(version: Version(0, 2, 0, pre: 'alpha')).verifyVersion(versionConstraint), false);
    expect(CoreInfo(version: Version(0, 2, 0)).verifyVersion(versionConstraint), false);
  });

  test('==', () {
    expect(CoreInfo(version: Version(0, 1, 0)) == CoreInfo(version: Version(0, 1, 0)), true);
    expect(CoreInfo(version: Version(0, 1, 0)) == CoreInfo(version: Version(0, 1, 0, build: '1')), false);
  });

  test('toString', () {
    expect(
      CoreInfo(version: Version(0, 1, 0)).toString(),
      equals(
        'CoreInfo(0.1.0, false, null, null, false, false, MessagingInfo(ChatMessagingInfo(null), SmsInfo(true, null), GroupMmsInfo(false, null, true, null)))',
      ),
    );
    expect(
      CoreInfo(version: Version(0, 1, 0), iceServersConfigured: true).toString(),
      equals(
        'CoreInfo(0.1.0, true, null, null, false, false, MessagingInfo(ChatMessagingInfo(null), SmsInfo(true, null), GroupMmsInfo(false, null, true, null)))',
      ),
    );
  });

  test('iceServersConfigured participates in equality', () {
    expect(
      CoreInfo(version: Version(0, 1, 0), iceServersConfigured: true) == CoreInfo(version: Version(0, 1, 0)),
      false,
    );
  });

  test('conferenceVideo participates in equality', () {
    expect(CoreInfo(version: Version(0, 1, 0), conferenceVideo: true) == CoreInfo(version: Version(0, 1, 0)), false);
  });

  test('declineUpdate participates in equality', () {
    expect(CoreInfo(version: Version(0, 1, 0), declineUpdate: true) == CoreInfo(version: Version(0, 1, 0)), false);
  });

  test('supportsPeerMessage', () {
    expect(CoreInfo(version: Version(0, 32, 0)).supportsPeerMessage, false);
    expect(CoreInfo(version: Version(0, 33, 0, pre: 'alpha')).supportsPeerMessage, true);
    expect(CoreInfo(version: Version(0, 33, 0, pre: 'alpha.1')).supportsPeerMessage, true);
    expect(CoreInfo(version: Version(0, 33, 0)).supportsPeerMessage, true);
    expect(CoreInfo(version: Version(0, 34, 5)).supportsPeerMessage, true);
    expect(CoreInfo(version: Version(2, 0, 0)).supportsPeerMessage, false);
  });

  test('supportsConferenceRejoin', () {
    expect(CoreInfo(version: Version(0, 38, 3)).supportsConferenceRejoin, false);
    expect(CoreInfo(version: Version(1, 0, 0, pre: 'alpha')).supportsConferenceRejoin, true);
    expect(CoreInfo(version: Version(1, 0, 0, pre: 'rc.1')).supportsConferenceRejoin, true);
    expect(CoreInfo(version: Version(1, 0, 0)).supportsConferenceRejoin, true);
    expect(CoreInfo(version: Version(1, 2, 0)).supportsConferenceRejoin, true);
    expect(CoreInfo(version: Version(2, 0, 0)).supportsConferenceRejoin, false);
  });

  test('supportsSessionTracking', () {
    expect(CoreInfo(version: Version(0, 34, 0)).supportsSessionTracking, false);
    expect(CoreInfo(version: Version(0, 35, 0, pre: 'alpha')).supportsSessionTracking, true);
    expect(CoreInfo(version: Version(0, 35, 0)).supportsSessionTracking, true);
    expect(CoreInfo(version: Version(0, 36, 2)).supportsSessionTracking, true);
    expect(CoreInfo(version: Version(2, 0, 0)).supportsSessionTracking, false);
  });
}
