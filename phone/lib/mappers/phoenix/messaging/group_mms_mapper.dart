import 'package:webtrit_phone/models/messaging/group_mms/group_mms.dart';

import 'message_attachment_mapper.dart';
import 'notification_mute_mapper.dart';
import 'sending_mapper.dart';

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
      sendingStatus: sendingStatusFromWire(map['sending_status']),
      // Absent from a core that does not keep them: the message status alone.
      recipients: [
        for (final r in (map['recipients'] as List? ?? const []).cast<Map<String, dynamic>>())
          GroupMmsRecipient(
            phoneNumber: r['phone_number'] as String,
            sendingStatus: sendingStatusFromWire(r['sending_status']),
            sendingFailure: sendingFailureFromWire(r['sending_failure']),
          ),
      ],
      // A message of files alone may come without text: shown by its files
      // rather than failing the page it came in.
      content: map['content'] as String? ?? '',
      createdAt: DateTime.parse(map['inserted_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      deletedAt: deletedAt is String ? DateTime.parse(deletedAt) : null,
      attachments: MessageAttachmentPhxMapper.listFromMap(map['attachments']),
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
