import 'package:test/test.dart';

import 'package:signaling/src/requests/call/call_requests.dart';

void main() {
  group('DeclineRequest', () {
    test('carries the SIP code it refuses the call with', () {
      const request = DeclineRequest(transaction: 't-1', line: 0, callId: 'c-1', code: 488);

      final json = request.toJson();

      expect(json['request'], 'decline');
      expect(json['code'], 488);
      final read = DeclineRequest.fromJson(json);
      expect(read.code, 488);
      expect(read.callId, 'c-1');
    });

    test('leaves the code to the server when none is given', () {
      const request = DeclineRequest(transaction: 't-1', line: 0, callId: 'c-1');

      final json = request.toJson();

      expect(json.containsKey('code'), isFalse);
      expect(DeclineRequest.fromJson(json).code, isNull);
    });

    test('two declines with different codes are not equal', () {
      const refused = DeclineRequest(transaction: 't-1', line: 0, callId: 'c-1', code: 488);
      const plain = DeclineRequest(transaction: 't-1', line: 0, callId: 'c-1');

      expect(refused, isNot(plain));
      expect(refused, const DeclineRequest(transaction: 't-1', line: 0, callId: 'c-1', code: 488));
    });
  });
}
