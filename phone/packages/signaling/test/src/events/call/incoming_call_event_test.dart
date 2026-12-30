import 'package:test/test.dart';

import 'package:signaling/src/events/call/incoming_call_event.dart';

void main() {
  const base = <String, dynamic>{
    'event': 'incoming_call',
    'line': 0,
    'call_id': 'qwerty',
    'callee': '123',
    'caller': '456',
  };

  test('$IncomingCallEvent reads the identity the server gave the offer', () {
    final event = IncomingCallEvent.fromJson({...base, 'offered_at': 1795000000000});

    expect(
      event,
      const IncomingCallEvent(line: 0, callId: 'qwerty', offeredAt: 1795000000000, callee: '123', caller: '456'),
    );
  });

  test('an offer from a server that does not name it has no identity', () {
    expect(IncomingCallEvent.fromJson(base).offeredAt, isNull);
  });

  // A decode that throws is taken as a failed connection, and the same event comes back in the
  // handshake after the reconnect.
  test('an identity that is not an integer is read as none, and the event still decodes', () {
    for (final value in <Object>['1795000000000', 1.795e12, true]) {
      final event = IncomingCallEvent.fromJson({...base, 'offered_at': value});

      expect(event.offeredAt, isNull, reason: '$value');
      expect(event.callId, 'qwerty');
    }
  });

  // The foreground-service hub hands events between isolates as JSON: the identity must survive.
  test('the identity survives a round trip through JSON, and is left out when absent', () {
    const named = IncomingCallEvent(line: 0, callId: 'qwerty', offeredAt: 1795000000000, callee: '123', caller: '456');

    expect(IncomingCallEvent.fromJson(named.toJson()), named);
    expect(IncomingCallEvent.fromJson(base).toJson(), isNot(contains('offered_at')));
  });

  test('two offers of one call id differ by their identity', () {
    const first = IncomingCallEvent(line: 0, callId: 'qwerty', offeredAt: 1, callee: '123', caller: '456');
    const second = IncomingCallEvent(line: 0, callId: 'qwerty', offeredAt: 2, callee: '123', caller: '456');

    expect(first, isNot(second));
  });
}
