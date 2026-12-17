import 'package:test/test.dart';

import 'package:api/api.dart';

// The whole page is decoded in one go, so a value this build does not know must
// land on `unrecognized` rather than throw: a throw here would take every record
// of the response with it.
void main() {
  Map<String, Object?> record({required String direction, required String status}) => {
    'call_id': 'OEk6Vq1n7chCC0G0098Syj4L',
    'callee': '*199',
    'caller': '111000555',
    'connect_time': '2026-09-16T09:14:38Z',
    'direction': direction,
    'disconnect_reason': 'Normal call clearing',
    'disconnect_time': '2026-09-16T09:14:47Z',
    'duration': 9,
    'status': status,
  };

  test('a direction or a status this build does not know decodes instead of throwing', () {
    final direction = CdrRecord.fromJson(record(direction: 'sideways', status: 'accepted'));
    final status = CdrRecord.fromJson(record(direction: 'outgoing', status: 'on_hold'));

    expect(direction.direction, CdrDirection.unrecognized);
    expect(status.status, CdrStatus.unrecognized);
  });
}
