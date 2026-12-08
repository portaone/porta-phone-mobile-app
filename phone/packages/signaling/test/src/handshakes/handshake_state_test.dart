import 'dart:convert';

import 'package:test/test.dart';

import 'package:signaling/src/events/events.dart';
import 'package:signaling/src/handshakes/handshakes.dart';

void main() {
  final stateHandshakeJson = '''
  {
    "handshake": "state",
    "keepalive_interval": 30000,
    "timestamp": 1662114679648,
    "registration": {
      "status": "registered"
    },
    "lines": [
      {
        "call_id": "qwertyuiopasdfghjklzxcvbnm",
        "call_logs": [
          [
            1662114479751,
            {
              "event": "incoming_call",
              "transaction": "transaction-1",
              "callee": "123",
              "caller": "456"
            }
          ]
        ]
      },
      null,
      null
    ]
  }
  ''';

  final stateHandshake = StateHandshake(
    keepaliveInterval: Duration(seconds: 30),
    timestamp: 1662114679648,
    registration: Registration(status: RegistrationStatus.registered),
    lines: [
      Line(
        callId: 'qwertyuiopasdfghjklzxcvbnm',
        callLogs: [
          CallEventLog(
            timestamp: 1662114479751,
            callEvent: IncomingCallEvent(
              transaction: 'transaction-1',
              line: 0,
              callId: 'qwertyuiopasdfghjklzxcvbnm',
              callee: '123',
              caller: '456',
            ),
          ),
        ],
      ),
      null,
      null,
    ],
    presenceInfos: [],
    dialogInfos: [],
    guestLine: null,
  );

  test('$StateHandshake fromJson', () {
    expect(StateHandshake.fromJson(json.decode(stateHandshakeJson) as Map<String, dynamic>), equals(stateHandshake));
  });

  test('$StateHandshake fromJson keeps the mark of a registration that failed on the service', () {
    final marked = json.decode(stateHandshakeJson) as Map<String, dynamic>;
    marked['registration'] = {
      'status': 'registration_failed',
      'code': 408,
      'reason': 'Request Timeout',
      'service_unreachable': true,
    };

    expect(
      StateHandshake.fromJson(marked).registration,
      const Registration(
        status: RegistrationStatus.registration_failed,
        code: 408,
        reason: 'Request Timeout',
        serviceUnreachable: true,
      ),
    );
  });

  test('$StateHandshake fromJson with dialog_infos state "trying" does not throw', () {
    final jsonWithTrying =
        json.decode('''
    {
      "handshake": "state",
      "keepalive_interval": 30000,
      "timestamp": 1662114679648,
      "registration": {"status": "registered"},
      "lines": [null, null],
      "dialog_infos": [{
        "id": "dlg-1",
        "entity_number": "124111",
        "state": "trying",
        "call_id": "abc123",
        "direction": "recipient",
        "arrival_version": "1",
        "arrival_time": "2026-04-19T16:07:00.000000Z"
      }],
      "presence_infos": [],
      "guest_line": {"call_id": null, "call_logs": []}
    }
    ''')
            as Map<String, dynamic>;

    expect(() => StateHandshake.fromJson(jsonWithTrying), returnsNormally);

    final result = StateHandshake.fromJson(jsonWithTrying);
    expect(result.dialogInfos.length, equals(1));
    expect(result.dialogInfos.first.state, equals(SignalingDialogState.trying));
  });

  test('$StateHandshake fromJson with unknown dialog_infos state falls back to unknown', () {
    final jsonWithUnknown =
        json.decode('''
    {
      "handshake": "state",
      "keepalive_interval": 30000,
      "timestamp": 1662114679648,
      "registration": {"status": "registered"},
      "lines": [null, null],
      "dialog_infos": [{
        "id": "dlg-2",
        "entity_number": "124111",
        "state": "some_future_state",
        "call_id": null,
        "direction": null,
        "arrival_version": "1",
        "arrival_time": "2026-04-19T16:07:00.000000Z"
      }],
      "presence_infos": [],
      "guest_line": {"call_id": null, "call_logs": []}
    }
    ''')
            as Map<String, dynamic>;

    final result = StateHandshake.fromJson(jsonWithUnknown);
    expect(result.dialogInfos.first.state, equals(SignalingDialogState.unknown));
  });

  test('$StateHandshake fromJson with null dialog_infos state falls back to unknown', () {
    final jsonWithNull =
        json.decode('''
    {
      "handshake": "state",
      "keepalive_interval": 30000,
      "timestamp": 1662114679648,
      "registration": {"status": "registered"},
      "lines": [null, null],
      "dialog_infos": [{
        "id": "dlg-3",
        "entity_number": "124111",
        "state": null,
        "call_id": null,
        "direction": null,
        "arrival_version": "1",
        "arrival_time": "2026-04-19T16:07:00.000000Z"
      }],
      "presence_infos": [],
      "guest_line": {"call_id": null, "call_logs": []}
    }
    ''')
            as Map<String, dynamic>;

    final result = StateHandshake.fromJson(jsonWithNull);
    expect(result.dialogInfos.first.state, equals(SignalingDialogState.unknown));
  });

  test('$StateHandshake fromJson without a conference key leaves conference null', () {
    expect(StateHandshake.fromJson(json.decode(stateHandshakeJson) as Map<String, dynamic>).conference, isNull);
  });

  test('$StateHandshake fromJson with conference null', () {
    final decoded = json.decode(stateHandshakeJson) as Map<String, dynamic>;
    decoded['conference'] = null;

    expect(StateHandshake.fromJson(decoded).conference, isNull);
  });

  test('$StateHandshake fromJson with a running conference', () {
    final decoded = json.decode(stateHandshakeJson) as Map<String, dynamic>;
    decoded['conference'] = {
      'room': 4242,
      'participants': [
        {'line': 0, 'call_id': 'qwertyuiopasdfghjklzxcvbnm', 'muted': false},
        {'line': 1, 'call_id': 'second', 'muted': true},
      ],
    };

    expect(
      StateHandshake.fromJson(decoded).conference,
      equals(
        const ConferenceInfo(
          room: 4242,
          participants: [
            ConferenceParticipant(line: 0, callId: 'qwertyuiopasdfghjklzxcvbnm'),
            ConferenceParticipant(line: 1, callId: 'second', muted: true),
          ],
        ),
      ),
    );
  });

  test('$StateHandshake fromJson takes the conference the client is in as a far end', () {
    final decoded = json.decode(stateHandshakeJson) as Map<String, dynamic>;
    decoded['conference_guest'] = {'room': 123, 'line': 0, 'host': 'Alice', 'video': false};

    expect(
      StateHandshake.fromJson(decoded).conferenceGuest,
      equals(const ConferenceGuestInfo(room: 123, line: 0, host: 'Alice', video: false)),
    );
  });

  test('$StateHandshake fromJson without conference_guest, or with null, is in none', () {
    final decoded = json.decode(stateHandshakeJson) as Map<String, dynamic>;
    expect(StateHandshake.fromJson(decoded).conferenceGuest, isNull);

    decoded['conference_guest'] = null;
    expect(StateHandshake.fromJson(decoded).conferenceGuest, isNull);
  });

  group('$StateHandshake call_logs', () {
    Map<String, dynamic> handshakeWith(List<dynamic> callLogs) =>
        json.decode(
              json.encode({
                'handshake': 'state',
                'keepalive_interval': 30000,
                'timestamp': 1662114679648,
                'registration': {'status': 'registered'},
                'lines': [
                  {'call_id': 'c1', 'call_logs': callLogs},
                ],
                'guest_line': {'call_id': null, 'call_logs': []},
              }),
            )
            as Map<String, dynamic>;
    final ringing = {'event': 'ringing'};

    test('an unknown event type keeps its place', () {
      final handshake = StateHandshake.fromJson(
        handshakeWith([
          [
            2,
            {'event': 'future_call_event'},
          ],
          [1, ringing],
        ]),
      );

      final logs = handshake.lines.single!.callLogs;
      expect(logs.first, const UnknownCallEventLog(timestamp: 2, eventType: 'future_call_event'));
      expect(logs.last, isA<CallEventLog>());
    });

    test('a known event that fails to parse still fails the handshake', () {
      expect(
        () => StateHandshake.fromJson(
          handshakeWith([
            [
              1,
              {'event': 'hangup', 'code': 'not a number'},
            ],
          ]),
        ),
        throwsA(anything),
      );
    });
  });
}
