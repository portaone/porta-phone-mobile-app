import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:webtrit_phone/services/services.dart';

/// The name of no network at all: nothing is checked or recorded under it.
const pushDeliveryNoNetwork = 'none';

/// The name the push delivery check files a network under: the kinds of
/// connection in use, e.g. `wifi` or `mobile+vpn`.
///
/// It tells Wi-Fi from mobile data, which is the split a blocked push channel
/// follows most often, but not one Wi-Fi from another nor one operator from
/// another: both need identifiers the app has no permission to read.
String pushDeliveryNetworkName(List<ConnectivityResult> results) {
  if (results.isEmpty) return pushDeliveryNoNetwork;
  return (results.map((result) => result.name).toList()..sort()).join('+');
}

/// The network now and then every change of it, as [pushDeliveryNetworkName]s,
/// read from the app's one [ConnectivityService].
Stream<String> pushDeliveryNetworkNames(ConnectivityService connectivity) {
  return Stream.multi((controller) {
    controller.add(pushDeliveryNetworkName(connectivity.currentConnectivityResults));
    final subscription = connectivity.connectivityResultsStream
        .map(pushDeliveryNetworkName)
        .listen(controller.add, onError: controller.addError, onDone: controller.close);
    controller.onCancel = subscription.cancel;
  });
}
