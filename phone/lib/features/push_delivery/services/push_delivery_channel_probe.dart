import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';

final _logger = Logger('PushDeliveryChannelProbe');

/// Tells whether the network lets the device reach the connection Google Play
/// services keep for incoming pushes.
///
/// Registering a token and delivering a push use different hosts: a network may
/// allow the first and still block the second, so a token says nothing about
/// delivery. This opens a plain TCP connection to the delivery host on the
/// ports Firebase documents and closes it at once - no data is sent.
///
/// A raw socket, because nothing else reaches that path:
/// * Google Play services hold one long-lived TCP connection to the delivery
///   host and every push arrives over it, but no API tells an app whether that
///   connection is up - Firebase hands out the token and nothing more;
/// * the delivery port speaks Google's own protocol over TLS, not HTTP, so an
///   HTTP client has nothing to ask there;
/// * ICMP is not available to an app, and a network that blocks the port often
///   lets a ping through anyway;
/// * a test push answers the question for real but costs: Firebase lowers the
///   priority of an app whose pushes end in no visible notification, so it
///   cannot be sent on every change of network. The probe costs nothing and is
///   what decides whether a test push is worth spending.
///
/// A passed probe is indirect evidence only: the connection can open while the
/// traffic on it is still dropped.
class PushDeliveryChannelProbe {
  const PushDeliveryChannelProbe({
    this.host = 'mtalk.google.com',
    this.ports = const [5228, 443],
    this.timeout = const Duration(seconds: 5),
  });

  final String host;

  /// Tried in order; the first that connects settles the probe.
  final List<int> ports;
  final Duration timeout;

  Future<bool> isReachable() async {
    for (final port in ports) {
      try {
        final socket = await Socket.connect(host, port, timeout: timeout);
        socket.destroy();
        return true;
      } catch (e) {
        _logger.info('$host:$port is not reachable: $e');
      }
    }
    return false;
  }
}
