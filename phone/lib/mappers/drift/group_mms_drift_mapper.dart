import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

import 'attachments_drift_mapper.dart';
import 'sending_drift_mapper.dart';

mixin GroupMmsDriftMapper on AttachmentsDriftMapper {
  GroupMmsConversation groupMmsConversationFromDrift(GroupMmsConversationData data) {
    return GroupMmsConversation(
      id: data.id,
      phoneNumbers: GroupMmsConversation.numbersFromKey(data.phoneNumbers),
      readOnly: data.readOnly,
      createdAt: data.createdAtRemote,
      updatedAt: data.updatedAtRemote,
    );
  }

  GroupMmsConversationData groupMmsConversationToDrift(GroupMmsConversation conversation) {
    return GroupMmsConversationData(
      id: conversation.id,
      phoneNumbers: GroupMmsConversation.numbersKey(conversation.phoneNumbers),
      readOnly: conversation.readOnly,
      createdAtRemote: conversation.createdAt,
      updatedAtRemote: conversation.updatedAt,
    );
  }

  GroupMmsMessage groupMmsMessageFromDrift(
    GroupMmsMessageData data, {
    List<MessageAttachmentData> attachments = const [],
  }) {
    final deletedAtUsec = data.deletedAtRemoteUsec;
    return GroupMmsMessage(
      attachments: attachments.map(messageAttachmentFromDrift).toList(),
      id: data.id,
      idKey: data.idKey,
      externalId: data.externalId,
      conversationId: data.conversationId,
      fromPhoneNumber: data.fromPhoneNumber,
      sendingStatus: sendingStatusFromDrift(data.sendingStatus),
      recipients: [
        for (final r in data.recipients)
          GroupMmsRecipient(
            phoneNumber: r.phoneNumber,
            sendingStatus: sendingStatusFromDrift(r.sendingStatus),
            sendingFailure: sendingFailureFromDrift(r.sendingFailure),
          ),
      ],
      content: data.content,
      createdAt: DateTime.fromMicrosecondsSinceEpoch(data.createdAtRemoteUsec),
      updatedAt: DateTime.fromMicrosecondsSinceEpoch(data.updatedAtRemoteUsec),
      deletedAt: deletedAtUsec != null ? DateTime.fromMicrosecondsSinceEpoch(deletedAtUsec) : null,
    );
  }

  /// The attachments of [message] as rows, for the write that replaces them
  /// in the transaction of the message; null when the core said nothing of
  /// them, which keeps those stored.
  List<MessageAttachmentData>? groupMmsMessageAttachmentsToDrift(GroupMmsMessage message) {
    final attachments = message.knownAttachments;
    if (attachments == null) return null;
    return [
      for (final attachment in attachments) messageAttachmentToDrift(ConversationKind.groupMms, message.id, attachment),
    ];
  }

  GroupMmsMessageData groupMmsMessageToDrift(GroupMmsMessage message) {
    return GroupMmsMessageData(
      id: message.id,
      idKey: message.idKey,
      externalId: message.externalId,
      conversationId: message.conversationId,
      fromPhoneNumber: message.fromPhoneNumber,
      sendingStatus: sendingStatusToDrift(message.sendingStatus),
      recipients: [
        for (final r in message.recipients)
          GroupMmsRecipientRecord(
            phoneNumber: r.phoneNumber,
            sendingStatus: sendingStatusToDrift(r.sendingStatus),
            sendingFailure: sendingFailureToDrift(r.sendingFailure),
          ),
      ],
      content: message.content,
      createdAtRemoteUsec: message.createdAt.microsecondsSinceEpoch,
      updatedAtRemoteUsec: message.updatedAt.microsecondsSinceEpoch,
      deletedAtRemoteUsec: message.deletedAt?.microsecondsSinceEpoch,
    );
  }

  GroupMmsMessageReadCursor groupMmsReadCursorFromDrift(GroupMmsMessageReadCursorData data) {
    return GroupMmsMessageReadCursor(
      conversationId: data.conversationId,
      tenantId: data.tenantId,
      userId: data.userId,
      time: DateTime.fromMicrosecondsSinceEpoch(data.timestampUsec),
    );
  }

  /// The mute half of the stored settings, read back in UTC as for SMS.
  ConversationUserSettings groupMmsUserSettingsFromDrift(GroupMmsConversationUserSettingsData data) {
    final mutedUntilUsec = data.mutedUntilUsec;
    return ConversationUserSettings(
      mute: NotificationMute(
        muted: data.muted,
        mutedUntil: mutedUntilUsec != null ? DateTime.fromMicrosecondsSinceEpoch(mutedUntilUsec, isUtc: true) : null,
      ),
    );
  }
}
