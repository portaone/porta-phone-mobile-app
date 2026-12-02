import 'package:flutter_test/flutter_test.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:webtrit_phone/features/call/models/models.dart';
import 'package:webtrit_phone/features/call/utils/ice_failure_diagnosis.dart';

RTCIceCandidate _candidate(String type) {
  return RTCIceCandidate('candidate:1 1 udp 2122260223 192.0.2.10 54321 typ $type generation 0', '0', 0);
}

Map<String, dynamic> _configuration(List<Map<String, dynamic>> servers) => {'iceServers': servers};

const _stun = <String, dynamic>{
  'urls': ['stun:stun.example.com:3478'],
};

Map<String, dynamic> _turn(List<String> urls) {
  return {'urls': urls, 'username': 'turn-user-name', 'credential': 'turn-credential-value'};
}

IceFailureDiagnosis _diagnose({
  required List<String> candidateTypes,
  List<ConnectivityResult> connectivity = const [ConnectivityResult.wifi],
  Map<String, dynamic>? rtcConfiguration,
}) {
  return IceFailureDiagnosis(
    candidates: candidateTypes.map(_candidate).toList(),
    connectivity: connectivity,
    rtcConfiguration: rtcConfiguration,
  );
}

void main() {
  group('what the failure is put down to', () {
    test('a call that gathered a reflexive candidate failed for another reason, and nothing is reported', () {
      final diagnosis = _diagnose(candidateTypes: ['host', 'srflx'], rtcConfiguration: _configuration([_stun]));

      expect(diagnosis.issue, IceConnectionIssue.iceFail);
      expect(diagnosis.finding, isNull);
    });

    test('a call that gathered a relay candidate failed for another reason, and nothing is reported', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host', 'relay'],
        rtcConfiguration: _configuration([
          _turn(['turns:turn.example.com:443']),
        ]),
      );

      expect(diagnosis.issue, IceConnectionIssue.iceFail);
      expect(diagnosis.finding, isNull);
    });

    test('a call that gathered nothing at all says nothing about the path', () {
      final diagnosis = _diagnose(candidateTypes: [], rtcConfiguration: _configuration([_stun]));

      expect(diagnosis.issue, IceConnectionIssue.iceFail);
      expect(diagnosis.finding, isNull);
    });

    test('host candidates only, with no TURN offered, asks for TURN over TCP or TLS', () {
      final diagnosis = _diagnose(candidateTypes: ['host', 'host'], rtcConfiguration: _configuration([_stun]));

      expect(diagnosis.issue, IceConnectionIssue.iceFailNoIcePath);
      expect(diagnosis.finding, IceFailureFinding.wannaTurnTcpTls);
      expect(diagnosis.turnTransports, isEmpty);
    });

    test('host candidates only, with TURN offered over UDP alone, asks for TURN over TCP or TLS', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        rtcConfiguration: _configuration([
          _stun,
          _turn(['turn:turn.example.com:3478', 'turn:turn.example.com:3478?transport=udp']),
        ]),
      );

      expect(diagnosis.finding, IceFailureFinding.wannaTurnTcpTls);
      expect(diagnosis.turnTransports, {TurnTransport.udp});
    });

    test('host candidates only, with TURN offered over TCP, says the relay that was there gave nothing', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        rtcConfiguration: _configuration([
          _turn(['turn:turn.example.com:3478', 'turn:turn.example.com:3478?transport=tcp']),
        ]),
      );

      expect(diagnosis.issue, IceConnectionIssue.iceFailNoIcePath);
      expect(diagnosis.finding, IceFailureFinding.turnGaveNoRelay);
      expect(diagnosis.turnTransports, {TurnTransport.udp, TurnTransport.tcp});
    });

    test('host candidates only, with TURN offered over TLS, says the relay that was there gave nothing', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        rtcConfiguration: _configuration([
          _turn(['turns:turn.example.com:443']),
        ]),
      );

      expect(diagnosis.finding, IceFailureFinding.turnGaveNoRelay);
      expect(diagnosis.turnTransports, {TurnTransport.tls});
    });

    test('a VPN on the device changes what the person is told, not what is reported', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        connectivity: [ConnectivityResult.wifi, ConnectivityResult.vpn],
        rtcConfiguration: _configuration([_stun]),
      );

      expect(diagnosis.issue, IceConnectionIssue.iceFailNoIcePathViaVpn);
      expect(diagnosis.finding, IceFailureFinding.wannaTurnTcpTls);
    });
  });

  group('how the servers are read', () {
    test('a single url string and the legacy url key are read like a list', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        rtcConfiguration: _configuration([
          {'urls': 'turn:turn.example.com:3478?transport=tcp'},
          {'url': 'turns:turn.example.com:443'},
        ]),
      );

      expect(diagnosis.turnTransports, {TurnTransport.tcp, TurnTransport.tls});
    });

    test('a connection whose configuration cannot be read is not said to have been offered no TURN', () {
      final diagnosis = _diagnose(candidateTypes: ['host']);

      expect(diagnosis.turnTransports, isNull);
      expect(diagnosis.turnOffer, 'unknown');
      // Nothing shows a relay over TCP or TLS was there, so the finding stays
      // the one that asks for it; the report says what it was based on.
      expect(diagnosis.finding, IceFailureFinding.wannaTurnTcpTls);
      expect(diagnosis.information.last, 'turn:unknown');
    });

    test('an unexpected shape of the server list is taken as offering no TURN', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        rtcConfiguration: {
          'iceServers': ['turn:turn.example.com:3478', 42, null],
        },
      );

      expect(diagnosis.turnTransports, isEmpty);
      expect(diagnosis.turnOffer, 'none');
    });
  });

  group('what goes into the report', () {
    test('counts the candidates by type for the log', () {
      final diagnosis = _diagnose(candidateTypes: ['host', 'host', 'srflx'], rtcConfiguration: _configuration([_stun]));

      expect(diagnosis.candidatesSummary, 'host=2, srflx=1, relay=0');
    });

    test('names the candidates, the connectivity and the transports TURN was offered over', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        connectivity: [ConnectivityResult.mobile, ConnectivityResult.vpn],
        rtcConfiguration: _configuration([
          _turn(['turn:turn.example.com:3478', 'turns:turn.example.com:443']),
        ]),
      );

      expect(diagnosis.information, ['ices:${_candidate('host').candidate}', 'connections:mobile,vpn', 'turn:udp,tls']);
    });

    test('says so when no TURN was offered', () {
      final diagnosis = _diagnose(candidateTypes: ['host'], rtcConfiguration: _configuration([_stun]));

      expect(diagnosis.information.last, 'turn:none');
    });

    test('never carries the TURN credentials or the server address', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        rtcConfiguration: _configuration([
          _turn(['turns:turn.example.com:443']),
        ]),
      );

      final report = diagnosis.information.join('\n');
      expect(report, isNot(contains('turn-user-name')));
      expect(report, isNot(contains('turn-credential-value')));
      expect(report, isNot(contains('turn.example.com')));
    });
  });

  group('the event a finding is counted as', () {
    // Analytics takes a name of up to 40 letters, digits and underscores that
    // starts with a letter, and drops an event named otherwise.
    test('each finding has an event name of its own that analytics accepts', () {
      final names = IceFailureFinding.values.map((finding) => finding.eventName).toList();

      expect(names, ['ice_failed_wanna_turn_tcp_tls', 'ice_failed_got_turn_no_relay']);
      for (final name in names) {
        expect(name, matches(RegExp(r'^[a-z][a-z0-9_]{0,39}$')));
      }
    });

    test('says which relay transports the call was offered and which networks the device was on', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        connectivity: [ConnectivityResult.mobile, ConnectivityResult.vpn],
        rtcConfiguration: _configuration([
          _turn(['turn:turn.example.com:3478', 'turns:turn.example.com:443']),
        ]),
      );

      expect(diagnosis.eventParameters, {'turn': 'udp,tls', 'network': 'mobile,vpn'});
    });

    test('never carries the TURN credentials or the server address', () {
      final diagnosis = _diagnose(
        candidateTypes: ['host'],
        rtcConfiguration: _configuration([
          _turn(['turns:turn.example.com:443']),
        ]),
      );

      final sent = diagnosis.eventParameters.toString();
      expect(sent, isNot(contains('turn-user-name')));
      expect(sent, isNot(contains('turn-credential-value')));
      expect(sent, isNot(contains('turn.example.com')));
    });
  });

  test('each finding has a title of its own, which is what tells the two apart in the console', () {
    expect(IceFailureFinding.wannaTurnTcpTls.title, 'ICE failed, WANNA TURN TCP/TLS');
    expect(IceFailureFinding.turnGaveNoRelay.title, 'ICE failed, GOT TURN TCP/TLS, NO RELAY');
  });
}
