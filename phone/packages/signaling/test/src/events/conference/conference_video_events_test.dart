import 'dart:convert';

import 'package:test/test.dart';

import 'package:signaling/signaling.dart';

Event decode(String source) => Event.fromJson(json.decode(source) as Map<String, dynamic>);

void main() {
  group('$ConferenceVideoUpdatedEvent', () {
    // The example of the Core conference guide, section 4.5.
    const source = '''
    {"event": "conference_video_updated", "room": 4242, "self": 1,
     "streams": [{"mid": "0", "feed": 2, "kind": "camera"},
                 {"mid": "1", "feed": 3, "kind": "screen"}],
     "publishers": [{"feed": 1, "display": "Alice", "line": null, "kinds": ["camera"]},
                    {"feed": 2, "display": "1002", "line": 0, "kinds": ["camera"]},
                    {"feed": 3, "display": "Bob", "line": 1, "kinds": ["camera", "screen"]}],
     "participants": [{"feed": 1, "display": "Alice", "number": "1001", "host": true, "muted": false},
                      {"feed": 2, "display": "1002", "number": "1002", "host": false, "muted": false},
                      {"feed": 3, "display": "Bob", "number": "1003", "host": false, "muted": true},
                      {"feed": 100, "display": "Ann", "host": false, "muted": false, "guest": true}],
     "talking": [1, 2], "speaker": 2, "presenter": 3}
    ''';
    const event = ConferenceVideoUpdatedEvent(
      room: 4242,
      self: 1,
      streams: [
        ConferenceVideoStream(mid: '0', feed: 2, kind: ConferenceVideoKind.camera),
        ConferenceVideoStream(mid: '1', feed: 3, kind: ConferenceVideoKind.screen),
      ],
      publishers: [
        ConferenceVideoPublisher(feed: 1, display: 'Alice', kinds: [ConferenceVideoKind.camera]),
        ConferenceVideoPublisher(feed: 2, display: '1002', line: 0, kinds: [ConferenceVideoKind.camera]),
        ConferenceVideoPublisher(
          feed: 3,
          display: 'Bob',
          line: 1,
          kinds: [ConferenceVideoKind.camera, ConferenceVideoKind.screen],
        ),
      ],
      participants: [
        ConferenceVideoParticipant(feed: 1, display: 'Alice', number: '1001', host: true),
        ConferenceVideoParticipant(feed: 2, display: '1002', number: '1002'),
        ConferenceVideoParticipant(feed: 3, display: 'Bob', number: '1003', muted: true),
        ConferenceVideoParticipant(feed: 100, display: 'Ann', guest: true),
      ],
      talking: [1, 2],
      speaker: 2,
      presenter: 3,
    );

    test('reads the guide example', () {
      expect(decode(source), equals(event));
    });

    test('an empty talking list is silence, not an older server', () {
      final decoded = Event.fromJson({...event.toJson(), 'talking': []}) as ConferenceVideoUpdatedEvent;

      expect(decoded.talking, isEmpty);
      expect(decoded.toJson()['talking'], isEmpty);
    });

    test('a talking entry that is not a feed is left out', () {
      final decoded =
          Event.fromJson({
                ...event.toJson(),
                'talking': [2, '3', null],
              })
              as ConferenceVideoUpdatedEvent;

      expect(decoded.talking, [2]);
    });

    test('speaker, presenter and talking are left out by Core when there is none', () {
      final decoded = Event.fromJson({
        'event': 'conference_video_updated',
        'room': 4242,
        'self': 2,
        'streams': [],
        'publishers': [],
        'participants': [
          {'feed': 1, 'display': null, 'host': true, 'muted': false},
        ],
      });

      expect(
        decoded,
        equals(
          const ConferenceVideoUpdatedEvent(
            room: 4242,
            self: 2,
            participants: [ConferenceVideoParticipant(feed: 1, host: true)],
          ),
        ),
      );
      expect((decoded as ConferenceVideoUpdatedEvent).talking, isNull);
      expect(decoded.toJson().containsKey('speaker'), isFalse);
      expect(decoded.toJson().containsKey('talking'), isFalse);
    });

    test('a malformed entry is left out and the event still reads', () {
      final decoded =
          Event.fromJson({
                'event': 'conference_video_updated',
                'room': 1,
                'self': 1,
                'streams': [
                  {'mid': 0, 'feed': 2, 'kind': 'camera'},
                  {'mid': '1', 'feed': 3, 'kind': 'camera'},
                ],
                'publishers': [
                  {'display': 'no feed'},
                  {'feed': 3, 'display': 5, 'kinds': 'camera'},
                ],
                'participants': [
                  'not a participant',
                  {'feed': 3, 'display': 'Bob', 'number': 1003},
                ],
              })
              as ConferenceVideoUpdatedEvent;

      expect(decoded.streams, const [ConferenceVideoStream(mid: '1', feed: 3, kind: ConferenceVideoKind.camera)]);
      expect(decoded.publishers, const [ConferenceVideoPublisher(feed: 3)]);
      expect(decoded.participants, const [ConferenceVideoParticipant(feed: 3, display: 'Bob')]);
    });

    test('a stream kind from a newer Core is unknown, not an error', () {
      final decoded =
          Event.fromJson({
                'event': 'conference_video_updated',
                'room': 1,
                'self': 1,
                'streams': [
                  {'mid': '0', 'feed': 2, 'kind': 'whiteboard'},
                ],
              })
              as ConferenceVideoUpdatedEvent;

      expect(decoded.streams.single.kind, ConferenceVideoKind.unknown);
    });
  });

  group('$ConferenceVideoFailedEvent', () {
    test('a room refusal names the PeerConnection and carries Janus code and text', () {
      final decoded = Event.fromJson({
        'event': 'conference_video_failed',
        'pc': 'publisher',
        'reason': 'Maximum number of active publishers (100) already reached',
        'code': 432,
      });

      expect(
        decoded,
        equals(
          const ConferenceVideoFailedEvent(
            pc: ConferenceVideoPc.publisher,
            reason: 'Maximum number of active publishers (100) already reached',
            code: 432,
          ),
        ),
      );
      expect(Event.fromJson(decoded.toJson()), equals(decoded));
    });

    test('a refusal relayed to an invited far end names the request instead', () {
      final decoded = Event.fromJson({
        'event': 'conference_video_failed',
        'request': 'conference_video_answer',
        'reason': 'not_subscribed',
      });

      expect(
        decoded,
        equals(const ConferenceVideoFailedEvent(request: 'conference_video_answer', reason: 'not_subscribed')),
      );
      expect(decoded.toJson(), {
        'event': 'conference_video_failed',
        'request': 'conference_video_answer',
        'reason': 'not_subscribed',
      });
    });
  });

  test('$ConferenceVideoFailedEvent without a text still reads', () {
    expect(
      Event.fromJson({'event': 'conference_video_failed', 'pc': 'subscriber', 'code': 428}),
      equals(const ConferenceVideoFailedEvent(pc: ConferenceVideoPc.subscriber, reason: '', code: 428)),
    );
  });

  group('$ConferenceVideoIceTrickleEvent', () {});

  test('$ConferenceVideoIceTrickleEvent with a pc from a newer Core is read, not failed', () {
    final decoded =
        Event.fromJson({
              'event': 'conference_video_ice_trickle',
              'pc': 'mixer',
              'candidate': {'candidate': 'c'},
            })
            as ConferenceVideoIceTrickleEvent;

    expect(decoded.pc, isNull);
  });
}
