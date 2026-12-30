import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  test('a failed SMS entry keeps the core refusal through a copy, and loses it when sent again', () {
    const entry = SmsOutboxMessageEntry(
      idKey: 'k1',
      fromPhoneNumber: '+18883333333',
      toPhoneNumber: '+12025550103',
      content: 'hi',
      conversationId: 7,
    );
    final failed = entry.toFailed('idempotency_key_reused');

    expect(failed.copyWith(createdAt: DateTime(2026)).failureCode, 'idempotency_key_reused');
    expect(failed.retry().failureCode, isNull);
  });

  test('a failed chat entry keeps the core refusal through a copy, and loses it when sent again', () {
    const entry = ChatOutboxMessageEntry(idKey: 'k1', chatId: 1, content: 'hi');
    final failed = entry.toFailed('forbidden');

    expect(failed.copyWith(createdAt: DateTime(2026)).failureCode, 'forbidden');
    expect(failed.retry().failureCode, isNull);
  });
}
