import 'package:test/test.dart';

import 'package:signaling/src/requests/call/call_requests.dart';

void main() {
  test(
    'DeclineRequest carries the SIP code it refuses the call with, and leaves it to the server when none is given',
    () {
      const request = DeclineRequest(transaction: 't-1', line: 0, callId: 'c-1', code: 488);

      final json = request.toJson();

      expect(json['request'], 'decline');
      expect(json['code'], 488);
      final read = DeclineRequest.fromJson(json);
      expect(read.code, 488);
      expect(read.callId, 'c-1');

      final plain = const DeclineRequest(transaction: 't-1', line: 0, callId: 'c-1').toJson();

      expect(plain.containsKey('code'), isFalse);
      expect(DeclineRequest.fromJson(plain).code, isNull);
    },
  );
}
