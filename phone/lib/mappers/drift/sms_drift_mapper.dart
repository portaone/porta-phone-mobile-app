import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

import 'attachments_drift_mapper.dart';
import 'sending_drift_mapper.dart';

typedef ConversationWithLastMessage = (SmsConversation, SmsMessage?);

mixin SmsDriftMapper on AttachmentsDriftMapper {
  SmsConversation conversationFromDrift(SmsConversationData data) {
    return SmsConversation(
      id: data.id,
      firstPhoneNumber: data.firstPhoneNumber,
      secondPhoneNumber: data.secondPhoneNumber,
      createdAt: data.createdAtRemote,
      updatedAt: data.updatedAtRemote,
    );
  }

  ConversationWithLastMessage conversationWithLastMessageFromDrift((SmsConversationData, SmsMessageData?) data) {
    final lastMessageData = data.$2;
    return (conversationFromDrift(data.$1), lastMessageData != null ? messageFromDrift(lastMessageData) : null);
  }

  SmsConversationData conversationToDrift(SmsConversation chat) {
    return SmsConversationData(
      id: chat.id,
      firstPhoneNumber: chat.firstPhoneNumber,
      secondPhoneNumber: chat.secondPhoneNumber,
      createdAtRemote: chat.createdAt,
      updatedAtRemote: chat.updatedAt,
    );
  }

  SmsMessage messageFromDrift(SmsMessageData data, {List<MessageAttachmentData> attachments = const []}) {
    return SmsMessage(
      attachments: attachments.map(messageAttachmentFromDrift).toList(),
      id: data.id,
      idKey: data.idKey,
      externalId: data.externalId,
      conversationId: data.conversationId,
      fromPhoneNumber: data.fromPhoneNumber,
      toPhoneNumber: data.toPhoneNumber,
      sendingStatus: sendingStatusFromDrift(data.sendingStatus),
      sendingFailure: sendingFailureFromDrift(data.sendingFailure),
      content: data.content,
      createdAt: DateTime.fromMicrosecondsSinceEpoch(data.createdAtRemoteUsec),
      updatedAt: DateTime.fromMicrosecondsSinceEpoch(data.updatedAtRemoteUsec),
      deletedAt: data.deletedAtRemoteUsec != null
          ? DateTime.fromMicrosecondsSinceEpoch(data.deletedAtRemoteUsec!)
          : null,
    );
  }

  /// The attachments of [message] as rows, for the write that replaces them
  /// in the transaction of the message; null when the core said nothing of
  /// them, which keeps those stored.
  List<MessageAttachmentData>? messageAttachmentsToDrift(SmsMessage message) {
    final attachments = message.knownAttachments;
    if (attachments == null) return null;
    return [
      for (final attachment in attachments) messageAttachmentToDrift(ConversationKind.sms, message.id, attachment),
    ];
  }

  SmsMessageData messageToDrift(SmsMessage message) {
    return SmsMessageData(
      id: message.id,
      idKey: message.idKey,
      externalId: message.externalId,
      conversationId: message.conversationId,
      fromPhoneNumber: message.fromPhoneNumber,
      toPhoneNumber: message.toPhoneNumber,
      sendingStatus: sendingStatusToDrift(message.sendingStatus),
      sendingFailure: sendingFailureToDrift(message.sendingFailure),
      content: message.content,
      createdAtRemoteUsec: message.createdAt.microsecondsSinceEpoch,
      updatedAtRemoteUsec: message.updatedAt.microsecondsSinceEpoch,
      deletedAtRemoteUsec: message.deletedAt?.microsecondsSinceEpoch,
    );
  }

  SmsSyncCursorType messageSyncCursorTypeEnumFromDrift(SmsSyncCursorTypeEnum type) {
    return SmsSyncCursorType.values.byName(type.name);
  }

  SmsSyncCursorTypeEnum messageSyncCursorTypeEnumToDrift(SmsSyncCursorType type) {
    return SmsSyncCursorTypeEnum.values.byName(type.name);
  }

  SmsMessageSyncCursor messageSyncCursorFromDrift(SmsMessageSyncCursorData data) {
    return SmsMessageSyncCursor(
      conversationId: data.conversationId,
      cursorType: messageSyncCursorTypeEnumFromDrift(data.cursorType),
      time: DateTime.fromMicrosecondsSinceEpoch(data.timestampUsec),
    );
  }

  SmsMessageSyncCursorData messageSyncCursorToDrift(SmsMessageSyncCursor cursor) {
    return SmsMessageSyncCursorData(
      conversationId: cursor.conversationId,
      cursorType: messageSyncCursorTypeEnumToDrift(cursor.cursorType),
      timestampUsec: cursor.time.microsecondsSinceEpoch,
    );
  }

  /// Reads the conversation's stored user settings; see
  /// [ChatsDriftMapper.userSettingsFromDrift] for why the mute's expiry comes
  /// back in UTC.
  ConversationUserSettings userSettingsFromDrift(SmsConversationUserSettingsData data) {
    final mutedUntilUsec = data.mutedUntilUsec;

    return ConversationUserSettings(
      mute: NotificationMute(
        muted: data.muted,
        mutedUntil: mutedUntilUsec != null ? DateTime.fromMicrosecondsSinceEpoch(mutedUntilUsec, isUtc: true) : null,
      ),
    );
  }

  SmsMessageReadCursor messageReadCursorFromDrift(SmsMessageReadCursorData data) {
    return SmsMessageReadCursor(
      conversationId: data.conversationId,
      userId: data.userId,
      time: DateTime.fromMicrosecondsSinceEpoch(data.timestampUsec),
    );
  }

  SmsMessageReadCursorData messageReadCursorToDrift(SmsMessageReadCursor cursor) {
    return SmsMessageReadCursorData(
      conversationId: cursor.conversationId,
      userId: cursor.userId,
      timestampUsec: cursor.time.microsecondsSinceEpoch,
    );
  }
}
