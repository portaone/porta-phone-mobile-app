import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';

MessagingSocketException _exception(Map<String, dynamic> details) {
  return MessagingSocketException('Error fetching chat conversation', details: details, topic: 'chat:1');
}

void main() {
  group('a request lost to the connection', () {
    test('a closed socket', () {
      expect(_exception({'code': kPhxSocketClosedCode}).isConnectionLoss, isTrue);
    });

    test('a closed channel', () {
      expect(_exception({'code': kPhxChannelClosedCode}).isConnectionLoss, isTrue);
    });

    test('a request nobody answered in time', () {
      expect(_exception({'code': kPhxTimeoutCode}).isConnectionLoss, isTrue);
    });
  });

  group('a request that failed for another reason', () {
    test('a socket error', () {
      expect(_exception({'code': kPhxSocketErrorCode}).isConnectionLoss, isFalse);
    });

    test('a refusal of the server', () {
      expect(_exception({'code': 'forbidden'}).isConnectionLoss, isFalse);
    });

    test('a failure with no code at all', () {
      expect(_exception(const {}).isConnectionLoss, isFalse);
    });
  });
}
