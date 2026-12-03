import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/chat_outbox_attempts.dart';

void main() {
  test('the seventh failed send is the last one by default', () {
    const attempts = ChatOutboxAttempts();
    final error = Exception('refused');

    expect(
      [for (var failedBefore = 0; failedBefore < 7; failedBefore++) attempts.isLast(failedBefore, error)],
      [false, false, false, false, false, false, true],
    );
  });

  test('a limit of one makes the first failure the last', () {
    expect(const ChatOutboxAttempts(limit: 1).isLast(0, Exception('refused')), isTrue);
  });

  test('an answer no retry changes makes the first failure the last', () {
    const attempts = ChatOutboxAttempts();

    for (final code in ['forbidden', 'message_not_found', 'chat_not_found']) {
      final error = MessagingSocketException('refused', details: {'code': code}, topic: 'chat:7');
      expect(attempts.isLast(0, error), isTrue, reason: code);
    }
  });

  test('a server error or a lost answer is retried', () {
    const attempts = ChatOutboxAttempts();

    for (final code in ['internal_server_error', 'timeout']) {
      final error = MessagingSocketException('failed', details: {'code': code}, topic: 'chat:7');
      expect(attempts.isLast(0, error), isFalse, reason: code);
    }
  });

  test('a send the connection took away is lost, not failed; one with no answer in time is failed', () {
    const attempts = ChatOutboxAttempts();
    MessagingSocketException error(String code) =>
        MessagingSocketException('failed', details: {'code': code}, topic: 'chat:7');

    expect(attempts.isLost(error('socket_closed')), isTrue);
    expect(attempts.isLost(error('channel_closed')), isTrue);
    expect(attempts.isLost(error('timeout')), isFalse);
    expect(attempts.isLost(error('internal_server_error')), isFalse);
    expect(attempts.isLost(Exception('failed')), isFalse);
  });
}
