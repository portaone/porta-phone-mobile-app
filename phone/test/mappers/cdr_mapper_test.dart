import 'package:flutter_test/flutter_test.dart';

import 'package:api/api.dart' as api;

import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class _Mapper with CdrApiMapper, CdrDriftMapper {}

// Two translations and one trap. The api package decides what the wire meant,
// this mapper decides what the app calls it, and the database mirrors the app's
// enums by NAME - so a value added to one enum and not the other only fails when
// a record carrying it is written.
void main() {
  final mapper = _Mapper();

  CdrRecord record({CallDirection direction = CallDirection.outgoing, CdrStatus status = CdrStatus.accepted}) =>
      CdrRecord(
        callId: 'OEk6Vq1n7chCC0G0098Syj4L',
        direction: direction,
        status: status,
        callee: '*199',
        calleeNumber: '*199',
        caller: '111000555',
        callerNumber: '111000555',
        connectTime: DateTime.utc(2026, 9, 16, 9, 14, 38),
        disconnectTime: DateTime.utc(2026, 9, 16, 9, 14, 47),
        disconnectReason: 'Normal call clearing',
        duration: const Duration(seconds: 9),
      );

  group('from the api', () {
    test('a call the adapter gives no disconnect reason for maps to an empty reason', () {
      final record = api.CdrRecord(
        callId: 'OEk6Vq1n7chCC0G0098Syj4L',
        callee: '*199',
        caller: '111000555',
        connectTime: DateTime.utc(2026, 9, 16, 9, 14, 38),
        direction: api.CdrDirection.outgoing,
        disconnectTime: DateTime.utc(2026, 9, 16, 9, 14, 47),
        duration: 9,
        status: api.CdrStatus.accepted,
      );

      expect(mapper.cdrFromApi(record).disconnectReason, isEmpty);
    });
  });

  group('through the database', () {
    test('every direction and every status survives the round trip', () {
      for (final direction in CallDirection.values) {
        final stored = mapper.cdrToDrift(record(direction: direction));

        expect(mapper.cdrFromDrift(stored).direction, direction, reason: '$direction');
      }
      for (final status in CdrStatus.values) {
        final stored = mapper.cdrToDrift(record(status: status));

        expect(mapper.cdrFromDrift(stored).status, status, reason: '$status');
      }
    });
  });
}
