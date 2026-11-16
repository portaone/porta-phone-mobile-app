import 'package:test/test.dart';

import 'package:signaling/src/requests/call/call_requests.dart';
import 'package:signaling/src/requests/call_request.dart';

void main() {
  group('DeclineUpdateRequest', () {
    test('carries the SIP code and reads back through the call request registry', () {
      const request = DeclineUpdateRequest(transaction: 't-1', line: 0, callId: 'c-1', code: 488);

      final json = request.toJson();

      expect(json['request'], 'decline_update');
      expect(json['code'], 488);
      expect(CallRequest.fromJson(json), request);
    });

    test('leaves the code to the server when none is given', () {
      const request = DeclineUpdateRequest(transaction: 't-1', line: 0, callId: 'c-1');

      expect(request.toJson().containsKey('code'), isFalse);
    });
  });
}
