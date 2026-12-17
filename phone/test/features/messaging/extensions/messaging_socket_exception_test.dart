import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';

MessagingSocketException _exception(Map<String, dynamic> details) {
  return MessagingSocketException('Error fetching chat conversation', details: details, topic: 'chat:1');
}

void main() {
  test('only a request lost to the connection counts as a connection loss', () {
    for (final (details, lost, reason) in [
      ({'code': kPhxSocketClosedCode}, true, 'a closed socket'),
      ({'code': kPhxChannelClosedCode}, true, 'a closed channel'),
      ({'code': kPhxTimeoutCode}, true, 'a request nobody answered in time'),
      ({'code': kPhxSocketErrorCode}, false, 'a socket error'),
      ({'code': 'forbidden'}, false, 'a refusal of the server'),
      (<String, dynamic>{}, false, 'a failure with no code at all'),
    ]) {
      expect(_exception(details).isConnectionLoss, lost, reason: reason);
    }
  });
}
