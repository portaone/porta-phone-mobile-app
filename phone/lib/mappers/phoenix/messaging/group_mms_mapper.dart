import 'package:webtrit_phone/models/messaging/group_mms/group_mms.dart';
import 'package:webtrit_phone/models/messaging/sms_conversation/sms_message.dart';

import 'notification_mute_mapper.dart';

class GroupMmsPhxMapper {
  static GroupMmsConversation conversationFromMap(Map<String, dynamic> map) {
    return GroupMmsConversation(
      id: map['id'] as int,
      phoneNumbers: (map['phone_numbers'] as List).cast<String>().toList()..sort(),
      readOnly: map['read_only'] == true,
      createdAt: DateTime.parse(map['inserted_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  /// A conversation reply with the requesting user's own state merged in.
  static GroupMmsConversationSnapshot snapshotFromMap(Map<String, dynamic> map) {
    final clearedBefore = map['cleared_before'];
    return GroupMmsConversationSnapshot(
      conversation: conversationFromMap(map),
      mute: NotificationMutePhxMapper.fromMapOrNull(map),
      clearedBefore: clearedBefore is String ? DateTime.parse(clearedBefore) : null,
    );
  }

  static GroupMmsMessage messageFromMap(Map<String, dynamic> map) {
    final deletedAt = map['deleted_at'];
    return GroupMmsMessage(
      id: map['id'] as int,
      idKey: map['idempotency_key'] as String?,
      externalId: map['external_id'] as String?,
      conversationId: map['group_mms_conversation_id'] as int,
      fromPhoneNumber: map['from_phone_number'] as String,
      // A status this app does not know yet must not fail the whole page.
      sendingStatus: SmsSendingStatus.values.asNameMap()[map['sending_status']] ?? SmsSendingStatus.sent,
      // A message without text (media of a later stage) is shown empty rather
      // than failing the page it came in.
      content: map['content'] as String? ?? '',
      createdAt: DateTime.parse(map['inserted_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      deletedAt: deletedAt is String ? DateTime.parse(deletedAt) : null,
    );
  }

  static GroupMmsMessageReadCursor readCursorFromMap(Map<String, dynamic> map) {
    return GroupMmsMessageReadCursor(
      conversationId: map['group_mms_conversation_id'] as int,
      tenantId: map['tenant_id'] as String? ?? '',
      userId: map['user_id'] as String,
      time: DateTime.parse(map['last_read_at'] as String),
    );
  }
}
