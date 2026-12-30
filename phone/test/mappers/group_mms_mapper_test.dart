import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/mappers/phoenix/messaging/group_mms_mapper.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  Map<String, dynamic> wire([Object? recipients]) => {
    'id': 900,
    'group_mms_conversation_id': 31,
    'external_id': 'bw-1',
    'idempotency_key': 'k1',
    'from_phone_number': '+12025550101',
    'sending_status': 'failed',
    'recipients': ?recipients,
    'content': 'hi',
    'inserted_at': '2026-12-15T10:00:00Z',
    'updated_at': '2026-12-15T10:01:00Z',
    'deleted_at': null,
  };

  test('reads each recipient with its status and reason', () {
    final message = GroupMmsPhxMapper.messageFromMap(
      wire([
        {'phone_number': '+16127777777', 'sending_status': 'delivered', 'sending_failure': null},
        {'phone_number': '+16125555555', 'sending_status': 'failed', 'sending_failure': 'cannot_receive'},
      ]),
    );

    expect(message.recipients, const [
      GroupMmsRecipient(phoneNumber: '+16127777777', sendingStatus: SendingStatus.delivered),
      GroupMmsRecipient(
        phoneNumber: '+16125555555',
        sendingStatus: SendingStatus.notDelivered,
        sendingFailure: DeliveryFailure(DeliveryFailureReason.cannotReceive),
      ),
    ]);
  });

  test('a reason this app does not know is no reason, and a core without recipients gives none', () {
    final unknown = GroupMmsPhxMapper.messageFromMap(
      wire([
        {'phone_number': '+16125555555', 'sending_status': 'failed', 'sending_failure': 'carrier_on_fire'},
      ]),
    );

    expect(unknown.recipients.single.sendingFailure, isNull);
    expect(GroupMmsPhxMapper.messageFromMap(wire()).recipients, isEmpty);
  });
}
