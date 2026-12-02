import 'package:test/test.dart';

import 'package:signaling/src/events/call/hangup_event.dart';

Map<String, dynamic> _hangupJson({Object? serviceUnreachable}) => {
  'event': 'hangup',
  'line': 0,
  'call_id': 'qwerty',
  'code': 408,
  'reason': 'Request Timeout',
  'service_unreachable': ?serviceUnreachable,
};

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

  test('a hangup the server marks as service unreachable says so', () {
    final event = HangupEvent.fromJson(_hangupJson(serviceUnreachable: true));

    expect(event.serviceUnreachable, isTrue);
    expect(event.code, 408);
  });

  test('a hangup without the mark is not service unreachable', () {
    expect(HangupEvent.fromJson(_hangupJson()).serviceUnreachable, isFalse);
    expect(HangupEvent.fromJson(_hangupJson(serviceUnreachable: false)).serviceUnreachable, isFalse);
  });

  test('the mark survives a round trip and is left out when not set', () {
    final marked = HangupEvent.fromJson(_hangupJson(serviceUnreachable: true));
    final plain = HangupEvent.fromJson(_hangupJson());

    expect(HangupEvent.fromJson(marked.toJson()), equals(marked));
    expect(plain.toJson().containsKey('service_unreachable'), isFalse);
  });
}
