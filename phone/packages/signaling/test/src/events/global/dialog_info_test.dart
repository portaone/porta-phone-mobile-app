import 'package:test/test.dart';

import 'package:signaling/src/events/global/dialog_info.dart';

void main() {
  Map<String, dynamic> baseJson({required String state, String? direction}) => {
    'id': 'dlg-1',
    'entity_number': '124111',
    'state': state,
    'call_id': 'abc123',
    'direction': direction,
    'arrival_version': '1',
    'arrival_time': '2026-04-19T16:07:00.000000Z',
  };

  test('an unknown or absent state falls back to SignalingDialogState.unknown', () {
    final unknown = SignalingDialogInfo.fromJson(baseJson(state: 'some_future_state'));
    final absent = SignalingDialogInfo.fromJson(baseJson(state: 'placeholder')..['state'] = null);

    expect(unknown.state, SignalingDialogState.unknown);
    expect(absent.state, SignalingDialogState.unknown);
  });

  test('an unknown or absent direction falls back to null', () {
    final unknown = SignalingDialogInfo.fromJson(baseJson(state: 'confirmed', direction: 'unknown_direction'));
    final absent = SignalingDialogInfo.fromJson(baseJson(state: 'confirmed'));

    expect(unknown.direction, isNull);
    expect(absent.direction, isNull);
  });
}
