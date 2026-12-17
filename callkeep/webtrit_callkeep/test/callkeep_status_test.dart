import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

/// [Callkeep.statusStream] and [Callkeep.currentStatus] are kept by [Callkeep] itself around
/// the platform's setUp and tearDown; the platform only has to complete. A fake platform is
/// enough to check them, no device is involved.
class _FakePlatform extends WebtritCallkeepPlatform with MockPlatformInterfaceMixin {
  @override
  Future<void> setUp(CallkeepOptions options) async {}

  @override
  Future<void> tearDown() async {}
}

const _options = CallkeepOptions(
  ios: CallkeepIOSOptions(
    localizedName: 'Test',
    maximumCallGroups: 1,
    maximumCallsPerCallGroup: 1,
    supportedHandleTypes: {CallkeepHandleType.number},
  ),
  android: CallkeepAndroidOptions(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final callkeep = Callkeep();

  setUp(() async {
    WebtritCallkeepPlatform.instance = _FakePlatform();
    // Callkeep is a singleton: bring it back to uninitialized whatever the previous test left.
    await callkeep.tearDown();
  });

  /// Runs [action] and returns the statuses the stream delivered meanwhile.
  Future<List<CallkeepStatus>> record(Future<void> Function() action) async {
    final events = <CallkeepStatus>[];
    final sub = callkeep.statusStream.listen(events.add);
    await action();
    // The broadcast stream delivers asynchronously.
    await pumpEventQueue();
    await sub.cancel();
    return events;
  }

  test('setUp moves through configuring to active', () async {
    final events = await record(() => callkeep.setUp(_options));

    expect(events, [CallkeepStatus.configuring, CallkeepStatus.active]);
    expect(callkeep.currentStatus, CallkeepStatus.active);
  });

  test('tearDown moves through terminating to uninitialized', () async {
    await callkeep.setUp(_options);

    final events = await record(callkeep.tearDown);

    expect(events, [CallkeepStatus.terminating, CallkeepStatus.uninitialized]);
    expect(callkeep.currentStatus, CallkeepStatus.uninitialized);
  });

  test('a second setUp and tearDown cycle reports the same statuses in order', () async {
    await callkeep.setUp(_options);
    await callkeep.tearDown();

    final events = await record(() async {
      await callkeep.setUp(_options);
      expect(callkeep.currentStatus, CallkeepStatus.active);
      await callkeep.tearDown();
    });

    expect(events, [
      CallkeepStatus.configuring,
      CallkeepStatus.active,
      CallkeepStatus.terminating,
      CallkeepStatus.uninitialized,
    ]);
    expect(callkeep.currentStatus, CallkeepStatus.uninitialized);
  });
}
