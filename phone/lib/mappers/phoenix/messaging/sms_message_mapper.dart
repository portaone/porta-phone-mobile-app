import 'package:webtrit_phone/models/models.dart';

import 'message_attachment_mapper.dart';
import 'sending_mapper.dart';

class SmsMessagePhxMapper {
  static SmsMessage fromMap(Map<String, dynamic> map) {
    return SmsMessage(
      id: map['id'] as int,
      idKey: map['idempotency_key'] as String,
      externalId: map['external_id'] != null ? map['external_id'] as String : null,
      conversationId: map['sms_conversation_id'] as int,
      fromPhoneNumber: map['from_phone_number'] as String,
      toPhoneNumber: map['to_phone_number'] as String,
      sendingStatus: sendingStatusFromWire(map['sending_status']),
      sendingFailure: sendingFailureFromWire(map['sending_failure']),
      content: map['content'] as String,
      createdAt: DateTime.parse(map['inserted_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      deletedAt: map['deleted_at'] != null ? DateTime.parse(map['deleted_at'] as String) : null,
      attachments: MessageAttachmentPhxMapper.listFromMap(map['attachments']),
    );
  }
}

mixin class SmsMessageMapperPhxMixin {
  SmsMessage fromMap(Map<String, dynamic> map) => SmsMessagePhxMapper.fromMap(map);
}
