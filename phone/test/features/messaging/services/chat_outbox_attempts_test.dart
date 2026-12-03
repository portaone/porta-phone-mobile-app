import 'package:flutter_test/flutter_test.dart';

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
}
