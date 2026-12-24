import 'package:test/test.dart';

import 'package:signaling/src/events/call/updating_call_event.dart';

void main() {
  const base = <String, dynamic>{
    'event': 'updating_call',
    'line': 0,
    'call_id': 'qwerty',
    'callee': '1003',
    'caller': '1001',
    'caller_display_name': 'Test 1001',
  };

  test('$UpdatingCallEvent reads identity_changed and writes it back', () {
    final event = UpdatingCallEvent.fromJson({...base, 'identity_changed': true});

    expect(event.identityChanged, isTrue);
    expect(event.toJson()['identity_changed'], isTrue);
    expect(UpdatingCallEvent.fromJson(event.toJson()), event);
  });

  test('an update without identity_changed keeps the party of the call', () {
    final event = UpdatingCallEvent.fromJson(base);

    expect(event.identityChanged, isFalse);
    expect(event.toJson().containsKey('identity_changed'), isFalse);
  });
}
