import 'dart:convert';

import 'package:test/test.dart';

import 'package:signaling/signaling.dart';

void main() {
  test('$UpdateDeclinedEvent is read from the server\'s message, with its code', () {
    const message = '''
    {
      "event": "update_declined",
      "transaction": "transaction 1",
      "line": 0,
      "call_id": "qwerty",
      "code": 488
    }
    ''';

    const event = UpdateDeclinedEvent(transaction: 'transaction 1', line: 0, callId: 'qwerty', code: 488);

    expect(Event.fromJson(json.decode(message) as Map<String, dynamic>), equals(event));
    expect(UpdateDeclinedEvent.fromJson(event.toJson()), equals(event));
  });

  test('$UpdateDeclinedEvent is read without a code', () {
    const message = '{"event": "update_declined", "line": 0, "call_id": "qwerty"}';

    expect(
      UpdateDeclinedEvent.fromJson(json.decode(message) as Map<String, dynamic>),
      equals(const UpdateDeclinedEvent(line: 0, callId: 'qwerty')),
    );
  });
}
