import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/mappers/phoenix/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  Map<String, dynamic> wire(String status) => {
    'id': 1,
    'idempotency_key': 'k1',
    'external_id': null,
    'sms_conversation_id': 7,
    'from_phone_number': '+12025550101',
    'to_phone_number': '+12025550103',
    'sending_status': status,
    'content': 'hi',
    'inserted_at': '2026-12-01T10:00:00Z',
    'updated_at': '2026-12-01T10:00:00Z',
  };

  test('a sending status the app does not know yet is read as sent, the known ones as they are', () {
    for (final (status, read) in [
      ('queued_by_carrier', SmsSendingStatus.sent),
      ('waiting', SmsSendingStatus.waiting),
      ('failed', SmsSendingStatus.failed),
      ('delivered', SmsSendingStatus.delivered),
    ]) {
      expect(SmsMessagePhxMapper.fromMap(wire(status)).sendingStatus, read, reason: status);
    }
  });
}
