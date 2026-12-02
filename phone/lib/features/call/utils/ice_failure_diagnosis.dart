import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:webtrit_phone/utils/utils.dart';

import '../extensions/extensions.dart';
import '../models/models.dart';

/// A transport a TURN server was offered to the call over.
enum TurnTransport { udp, tcp, tls }

/// What an ICE failure without a media path is put down to, the title it is
/// reported under and the event it is counted as.
enum IceFailureFinding {
  /// The call was offered no relay over TCP or TLS. When UDP is closed, the
  /// usual cause of this failure, that is the only kind that would have
  /// carried it: the media server itself takes media over UDP alone.
  wannaTurnTcpTls('ICE failed, WANNA TURN TCP/TLS', 'ice_failed_wanna_turn_tcp_tls'),

  /// The call was offered a relay over TCP or TLS and still gathered no relay
  /// candidate: the relay is unreachable from this network, or refused the
  /// credentials.
  turnGaveNoRelay('ICE failed, GOT TURN TCP/TLS, NO RELAY', 'ice_failed_got_turn_no_relay');

  const IceFailureFinding(this.title, this.eventName);

  /// The text of the crash report, which carries what the call gathered.
  final String title;

  /// The analytics event every such failure is counted as.
  ///
  /// The crash report is not a count: the same report from the same place is
  /// recorded once in a while, and a non-fatal one can be dropped before it is
  /// sent. An analytics event is neither held back nor dropped.
  final String eventName;
}

/// What a failed ICE connection says about the media path, read from what the
/// call gathered and from the servers it was given to gather with.
///
/// Only meaningful while the device reports a network: without one the failure
/// needs no explaining.
class IceFailureDiagnosis {
  IceFailureDiagnosis({
    required Iterable<RTCIceCandidate> candidates,
    required List<ConnectivityResult> connectivity,
    required Map<String, dynamic>? rtcConfiguration,
  }) : _candidates = List.unmodifiable(candidates),
       _connectivity = List.unmodifiable(connectivity),
       turnTransports = _turnTransportsOf(rtcConfiguration);

  final List<RTCIceCandidate> _candidates;
  final List<ConnectivityResult> _connectivity;

  /// The transports the call was offered a relay over: empty when it was
  /// offered none, null when its configuration could not be read - the
  /// connection was gone by then - and so nothing is known either way.
  final Set<TurnTransport>? turnTransports;

  /// [turnTransports] as one word for a log line and for the report:
  /// `unknown`, `none`, or the transports.
  String get turnOffer {
    final transports = turnTransports;
    if (transports == null) return 'unknown';
    return transports.isEmpty ? 'none' : transports.map((transport) => transport.name).join(',');
  }

  /// How many candidates of each type the call gathered, for a log line.
  String get candidatesSummary {
    final (host, relay, srflx) = _candidates.typesCount;
    return 'host=$host, srflx=$srflx, relay=$relay';
  }

  /// Whether the call found no way out of its own network.
  ///
  /// Host candidates alone mean no reflexive address was learned: the STUN
  /// server did not answer in time. The usual reason is outgoing UDP closed by
  /// a firewall, which is also what stops the media. It is not the only one:
  /// the STUN server alone may be blocked or unresolvable, a VPN or an
  /// IPv6-only network may keep it out of reach, the failure may have come
  /// before gathering finished, or a candidate filter set on the device may
  /// have dropped the rest. So this is a likely cause, not a proven one, and
  /// the failure itself may have another - a restrictive NAT, or the media
  /// server's own address or ports.
  ///
  /// No candidates at all is a different story - gathering never ran - and is
  /// left out.
  bool get noMediaPath {
    final (host, relay, srflx) = _candidates.typesCount;
    return srflx == 0 && relay == 0 && host != 0;
  }

  bool get _viaVpn => _connectivity.contains(ConnectivityResult.vpn);

  /// What the person on the call is told.
  IceConnectionIssue get issue {
    if (!noMediaPath) return IceConnectionIssue.iceFail;
    return _viaVpn ? IceConnectionIssue.iceFailNoIcePathViaVpn : IceConnectionIssue.iceFailNoIcePath;
  }

  /// What the failure is reported as, or null when it has another cause and
  /// says nothing about relays.
  IceFailureFinding? get finding {
    if (!noMediaPath) return null;

    // An unreadable configuration does not show such a relay was there, so it
    // is not claimed: the report carries `turn:unknown` to say what this rests on.
    final transports = turnTransports ?? const <TurnTransport>{};
    final relayOverTcpOffered = transports.contains(TurnTransport.tcp) || transports.contains(TurnTransport.tls);
    return relayOverTcpOffered ? IceFailureFinding.turnGaveNoRelay : IceFailureFinding.wannaTurnTcpTls;
  }

  /// The lines attached to the report.
  ///
  /// The servers are reduced to their transports on purpose: the entries carry
  /// TURN credentials, and neither those nor the deployment's addresses belong
  /// in a crash console.
  List<String> get information => [
    'ices:${_candidates.map((candidate) => candidate.candidate).join('\n')}',
    'connections:${_connectivity.map((result) => result.name).join(',')}',
    'turn:$turnOffer',
  ];

  /// What the event that counts the [finding] says about the call: the relay
  /// transports it was offered and the networks the device was on.
  Map<String, Object> get eventParameters => {
    'turn': turnOffer,
    'network': _connectivity.map((result) => result.name).join(','),
  };

  /// Records the [finding], if there is one, as a non-fatal event: the call
  /// failed, the app did not.
  void report() {
    switch (finding) {
      case null:
        return;
      case IceFailureFinding.wannaTurnTcpTls:
        _reportWannaTurnTcpTls(information);
      case IceFailureFinding.turnGaveNoRelay:
        _reportTurnGaveNoRelay(information);
    }
  }

  static Set<TurnTransport>? _turnTransportsOf(Map<String, dynamic>? rtcConfiguration) {
    if (rtcConfiguration == null) return null;

    final servers = rtcConfiguration['iceServers'];
    if (servers is! List) return const {};

    return Set.unmodifiable({
      for (final server in servers)
        if (server is Map)
          for (final url in _urlsOf(server)) ?_turnTransportOf(url),
    });
  }

  /// The URLs of one `RTCIceServer` entry: `urls` as a list or a single
  /// string, or the legacy singular `url` the plugin still accepts.
  static Iterable<String> _urlsOf(Map<dynamic, dynamic> server) {
    final urls = server['urls'] ?? server['url'];
    return switch (urls) {
      String url => [url],
      List<dynamic> list => list.whereType<String>(),
      _ => const [],
    };
  }

  /// The transport a TURN URL names, or null for a URL that is not TURN.
  ///
  /// `turns:` is TLS whatever else it says; `turn:` is UDP unless it asks for
  /// TCP with `?transport=tcp`.
  static TurnTransport? _turnTransportOf(String url) {
    final lower = url.toLowerCase();
    if (lower.startsWith('turns:')) return TurnTransport.tls;
    if (!lower.startsWith('turn:')) return null;
    return lower.contains('transport=tcp') ? TurnTransport.tcp : TurnTransport.udp;
  }
}

// One function per finding, each taking its own stack trace: the crash console
// groups events by their top frames, so a shared helper would merge the two
// findings into one issue under whichever title came last.

void _reportWannaTurnTcpTls(List<String> information) {
  CrashlyticsUtils.recordError(
    IceFailureFinding.wannaTurnTcpTls.title,
    stack: StackTrace.current,
    information: information,
  );
}

void _reportTurnGaveNoRelay(List<String> information) {
  CrashlyticsUtils.recordError(
    IceFailureFinding.turnGaveNoRelay.title,
    stack: StackTrace.current,
    information: information,
  );
}
