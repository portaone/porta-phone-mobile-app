import 'package:test/test.dart';

import 'package:signaling/src/events/call/hangup_event.dart';

void main() {
  const base = <String, dynamic>{
    'event': 'hangup',
    'line': 0,
    'call_id': 'qwerty',
    'code': 402,
    'reason': 'Call Rejected',
  };

  test('$HangupEvent reads the cause the server named', () {
    final event = HangupEvent.fromJson({...base, 'cause': 'payment_required'});

    expect(
      event,
      const HangupEvent(line: 0, callId: 'qwerty', code: 402, reason: 'Call Rejected', cause: 'payment_required'),
    );
  });

  test('$HangupEvent from a server that names no cause has none', () {
    final event = HangupEvent.fromJson(base);

    expect(event.cause, isNull);
    expect(event, const HangupEvent(line: 0, callId: 'qwerty', code: 402, reason: 'Call Rejected'));
  });

  test('$HangupEvent keeps a cause this client does not know as it came', () {
    expect(HangupEvent.fromJson({...base, 'cause': 'destination_barred'}).cause, 'destination_barred');
  });

  test('$HangupEvent writes the cause only when there is one', () {
    final named = HangupEvent.fromJson({...base, 'cause': 'payment_required'});

    expect(named.toJson()['cause'], 'payment_required');
    expect(HangupEvent.fromJson(base).toJson().containsKey('cause'), isFalse);
  });
}
