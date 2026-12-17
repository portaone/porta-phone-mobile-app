import 'dart:convert';

import 'package:test/test.dart';

import 'package:signaling/src/events/call/call_error_event.dart';
import 'package:signaling/src/events/line/line_error_event.dart';
import 'package:signaling/src/events/session/session_error_event.dart';

import '../error_event_jsons.dart';
import '../event_jsons.dart';

void main() {
  test('an error event is read at the scope it names: a call needs a call id, a line its line, a session any', () {
    Object? call(String json) => CallErrorEvent.tryFromJson(jsonDecode(json) as Map<String, dynamic>);
    Object? line(String json) => LineErrorEvent.tryFromJson(jsonDecode(json) as Map<String, dynamic>);
    Object? session(String json) => SessionErrorEvent.tryFromJson(jsonDecode(json) as Map<String, dynamic>);

    final cases = <String, (Object?, Object?, Object?)>{
      callErrorEventJson1: (
        CallErrorEvent(
          transaction: 'transaction 1',
          line: 0,
          callId: 'qwerty',
          code: 123,
          reason: 'some error message 1',
        ),
        isNotNull,
        isNotNull,
      ),
      callErrorEventJson2: (
        CallErrorEvent(line: 0, callId: 'qwerty', code: 123, reason: 'some error message 1'),
        isNotNull,
        isNotNull,
      ),
      lineErrorEventJson1: (
        null,
        LineErrorEvent(transaction: 'transaction 1', line: 0, code: 123, reason: 'some error message 1'),
        isNotNull,
      ),
      lineErrorEventJson2: (null, LineErrorEvent(line: 0, code: 123, reason: 'some error message 1'), isNotNull),
      sessionErrorEventJson1: (
        null,
        null,
        SessionErrorEvent(transaction: 'transaction 1', code: 123, reason: 'some error message 1'),
      ),
      sessionErrorEventJson2: (null, null, SessionErrorEvent(code: 123, reason: 'some error message 1')),
      eventJsonEmpty: (null, null, null),
    };

    for (final MapEntry(key: json, value: (asCall, asLine, asSession)) in cases.entries) {
      expect(call(json), asCall is Matcher ? asCall : equals(asCall), reason: 'call: $json');
      expect(line(json), asLine is Matcher ? asLine : equals(asLine), reason: 'line: $json');
      expect(session(json), asSession is Matcher ? asSession : equals(asSession), reason: 'session: $json');
    }
  });
}
