import 'dart:convert';

import 'package:test/test.dart';

import 'package:signaling/src/events/events.dart';

void main() {
  const participants = [
    ConferenceParticipant(line: 0, callId: 'abc'),
    ConferenceParticipant(line: 1, callId: 'def', muted: true),
  ];

  group('$ConferenceParticipant', () {
    test('fromJson reads muted, absent muted means false', () {
      expect(
        ConferenceParticipant.fromJson({'line': 1, 'call_id': 'def', 'muted': true}),
        equals(const ConferenceParticipant(line: 1, callId: 'def', muted: true)),
      );
      expect(ConferenceParticipant.fromJson({'line': 0, 'call_id': 'abc'}).muted, isFalse);
    });
  });

  group('$ConferenceOfferEvent', () {
    final eventJson = '''
    {
      "event": "conference_offer",
      "room": 4242,
      "jsep": {"type": "offer", "sdp": "v=0"},
      "participants": [
        {"line": 0, "call_id": "abc", "muted": false},
        {"line": 1, "call_id": "def", "muted": true}
      ]
    }
    ''';
    const event = ConferenceOfferEvent(room: 4242, jsep: {'type': 'offer', 'sdp': 'v=0'}, participants: participants);

    test('Event.fromJson dispatches it as a session event', () {
      expect(Event.fromJson(json.decode(eventJson) as Map<String, dynamic>), equals(event));
    });
  });

  group('$ConferenceIceTrickleEvent', () {
    test('the completed marker becomes a null candidate and back', () {
      final decoded = Event.fromJson({
        'event': 'conference_ice_trickle',
        'candidate': {'completed': true},
      });

      expect(decoded, equals(const ConferenceIceTrickleEvent(candidate: null)));
      expect((decoded as ConferenceIceTrickleEvent).toJson()['candidate'], {'completed': true});
    });
  });

  group('$ConferenceFailedEvent', () {
    test('room and detail are optional, and toJson omits them when absent', () {
      const event = ConferenceFailedEvent(reason: 'room_create_failed: boom');

      expect(Event.fromJson({'event': 'conference_failed', 'reason': 'room_create_failed: boom'}), equals(event));
      expect(event.toJson(), {'event': 'conference_failed', 'reason': 'room_create_failed: boom'});
    });
  });
}
