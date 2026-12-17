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
    test('a call that gathered a reflexive or a relay candidate, or nothing at all, reports nothing', () {
      final cases = <String, (List<String>, Map<String, dynamic>)>{
        'reflexive': (['host', 'srflx'], _configuration([_stun])),
        'relay': (
          ['host', 'relay'],
          _configuration([
            _turn(['turns:turn.example.com:443']),
          ]),
        ),
        'nothing': (<String>[], _configuration([_stun])),
      };
      for (final MapEntry(key: name, value: (types, configuration)) in cases.entries) {
        final diagnosis = _diagnose(candidateTypes: types, rtcConfiguration: configuration);

        expect(diagnosis.issue, IceConnectionIssue.iceFail, reason: name);
        expect(diagnosis.finding, isNull, reason: name);
      }
    });

    test('host candidates only: TURN over TCP or TLS is asked for unless it was offered and gave nothing', () {
      final cases = <String, (List<Map<String, dynamic>>, IceFailureFinding, Set<TurnTransport>)>{
        'no TURN': ([_stun], IceFailureFinding.wannaTurnTcpTls, {}),
        'TURN over UDP alone': (
          [
            _stun,
            _turn(['turn:turn.example.com:3478', 'turn:turn.example.com:3478?transport=udp']),
          ],
          IceFailureFinding.wannaTurnTcpTls,
          {TurnTransport.udp},
        ),
        'TURN over TCP': (
          [
            _turn(['turn:turn.example.com:3478', 'turn:turn.example.com:3478?transport=tcp']),
          ],
          IceFailureFinding.turnGaveNoRelay,
          {TurnTransport.udp, TurnTransport.tcp},
        ),
        'TURN over TLS': (
          [
            _turn(['turns:turn.example.com:443']),
          ],
          IceFailureFinding.turnGaveNoRelay,
          {TurnTransport.tls},
        ),
      };
      for (final MapEntry(key: name, value: (servers, finding, transports)) in cases.entries) {
        final diagnosis = _diagnose(candidateTypes: ['host', 'host'], rtcConfiguration: _configuration(servers));

        expect(diagnosis.issue, IceConnectionIssue.iceFailNoIcePath, reason: name);
        expect(diagnosis.finding, finding, reason: name);
        expect(diagnosis.turnTransports, transports, reason: name);
      }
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
  });

  group('the event a finding is counted as', () {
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
  });
}
