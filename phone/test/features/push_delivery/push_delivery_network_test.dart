import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';

import '../../mocks/fake_connectivity_service.dart';

/// How the push delivery check names a network, and where it learns of it.
void main() {
  test('a network is named by the kinds of connection in use, in a stable order; no network is none', () {
    for (final (results, name) in <(List<ConnectivityResult>, String)>[
      (const [ConnectivityResult.wifi], 'wifi'),
      (const [ConnectivityResult.vpn, ConnectivityResult.mobile], 'mobile+vpn'),
      (const [ConnectivityResult.mobile, ConnectivityResult.vpn], 'mobile+vpn'),
      (const [ConnectivityResult.none], pushDeliveryNoNetwork),
      (const [], pushDeliveryNoNetwork),
    ]) {
      expect(pushDeliveryNetworkName(results), name, reason: '$results');
    }
  });

  test('the names come from the connectivity service: the network now, then each change', () async {
    final connectivity = FakeConnectivityService(initialResult: ConnectivityResult.wifi);
    addTearDown(connectivity.dispose);
    final names = <String>[];
    final subscription = pushDeliveryNetworkNames(connectivity).listen(names.add);
    await pumpEventQueue();
    expect(names, ['wifi']);

    connectivity.setConnectivityResults(const [ConnectivityResult.wifi, ConnectivityResult.vpn]);
    connectivity.setConnectivityResults(const [ConnectivityResult.none]);
    await pumpEventQueue();
    expect(names, ['wifi', 'vpn+wifi', 'none']);

    await subscription.cancel();
    connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
    await pumpEventQueue();
    expect(names, ['wifi', 'vpn+wifi', 'none'], reason: 'a cancelled listener hears nothing more');
  });
}
