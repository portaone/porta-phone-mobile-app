import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/mappers/phoenix/messaging/notification_mute_mapper.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  // The mute is a pair of fields, and the three states it can express are not
  // interchangeable: "not muted", "muted forever" and "muted until a moment".
  // Reading them apart is the whole job of this mapper.
  group('reading the mute pair off a payload', () {
    test('a conversation without the fields reads as nothing known, one with them reads them', () {
      // A core without the functionality sends the conversation bare. That is
      // not "not muted" - storing it as such would invent a row per
      // conversation on every sync - it is the absence of an answer.
      expect(NotificationMutePhxMapper.fromMapOrNull({'id': 42, 'name': 'engineering'}), null);

      final mute = NotificationMutePhxMapper.fromMapOrNull({
        'id': 42,
        'notifications_muted': true,
        'notifications_muted_until': null,
      });

      expect(mute, const NotificationMute(muted: true));
    });

    test('muted forever, muted until a moment and not muted read apart', () {
      final cases = <(String, bool, String?, NotificationMute)>[
        ('muted with no expiration is muted forever', true, null, const NotificationMute(muted: true)),
        (
          'muted with an expiration keeps the moment, microseconds and all',
          true,
          '2026-09-01T18:00:00.000000Z',
          NotificationMute(muted: true, mutedUntil: DateTime.utc(2026, 9, 1, 18)),
        ),
        ('not muted reads as none, so a stored value compares equal to it', false, null, NotificationMute.none),
      ];
      for (final (reason, muted, until, expected) in cases) {
        final mute = NotificationMutePhxMapper.fromMap({
          'chat_id': 42,
          'notifications_muted': muted,
          'notifications_muted_until': until,
        });

        expect(mute, expected, reason: reason);
        expect(mute.mutedUntil, expected.mutedUntil, reason: reason);
      }
      expect(const NotificationMute(muted: true).isActiveAt(DateTime.utc(2999)), isTrue);
    });

    test('a null flag reads as not muted rather than throwing', () {
      // A failed cast here would surface inside the personal-topic stream and
      // restart the whole sync; a payload this odd degrades to "not muted".
      expect(NotificationMutePhxMapper.fromMap({'notifications_muted': null}), NotificationMute.none);
      expect(NotificationMutePhxMapper.fromMapOrNull({'id': 42, 'notifications_muted': null}), null);
    });
  });

  // The core refuses a timestamp without an offset rather than guessing at the
  // zone, and Dart writes an offset only for a UTC value. A local DateTime
  // handed straight to `toIso8601String` is exactly the string that comes back
  // as `invalid_mute_expiration`.
  group('building a mute request', () {
    test('no expiration sends no field at all, which is the protocol forever', () {
      expect(NotificationMutePhxMapper.toMuteRequest(null), isEmpty);
    });

    test('a local time is sent with an offset, and a time already in utc survives unchanged', () {
      final until = DateTime(2026, 9, 1, 18);

      final muteRequest = NotificationMutePhxMapper.toMuteRequest(until);
      final mutedUntil = muteRequest['muted_until'] as String;

      expect(mutedUntil, endsWith('Z'));
      expect(DateTime.parse(mutedUntil).isAtSameMomentAs(until), isTrue);

      final utcRequest = NotificationMutePhxMapper.toMuteRequest(DateTime.utc(2026, 9, 1, 18));

      expect(utcRequest['muted_until'], '2026-09-01T18:00:00.000Z');
    });
  });

  // The state is derived on every read because the expiry passes silently:
  // no job clears the flag, no event tells the client.
  group('a mute expires on its own', () {
    test('a timed mute is active before its moment and not after it; an unmuted one never is', () {
      final mute = NotificationMute(muted: true, mutedUntil: DateTime.utc(2026, 9, 1, 18));

      expect(mute.isActiveAt(DateTime.utc(2026, 9, 1, 17, 59, 59)), isTrue);
      expect(mute.isActiveAt(DateTime.utc(2026, 9, 1, 18)), isFalse);
      expect(mute.isActiveAt(DateTime.utc(2026, 9, 1, 18, 0, 1)), isFalse);

      final unmuted = NotificationMute(muted: false, mutedUntil: DateTime.utc(2999));

      expect(unmuted.isActiveAt(DateTime.utc(2026)), isFalse);
    });
  });
}
