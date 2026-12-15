import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

/// The group MMS outbox, as [SmsOutboxDriftMapper] is the SMS one.
mixin GroupMmsOutboxDriftMapper {
  GroupMmsOutboxMessageEntry groupMmsOutboxMessageFromDrift(GroupMmsOutboxMessageData data) {
    return GroupMmsOutboxMessageEntry(
      idKey: data.idKey,
      fromPhoneNumber: data.fromPhoneNumber,
      toPhoneNumbers: GroupMmsConversation.numbersFromKey(data.toPhoneNumbers),
      content: data.content,
      conversationId: data.conversationId,
      sendAttempts: data.sendAttempts,
      state: ChatOutboxState.values.byName(data.state.name),
      failureCode: data.failureCode,
      createdAt: data.createdAt,
    );
  }

  GroupMmsOutboxMessageData groupMmsOutboxMessageToDrift(GroupMmsOutboxMessageEntry entry) {
    return GroupMmsOutboxMessageData(
      idKey: entry.idKey,
      fromPhoneNumber: entry.fromPhoneNumber,
      toPhoneNumbers: GroupMmsConversation.numbersKey(entry.toPhoneNumbers),
      content: entry.content,
      conversationId: entry.conversationId,
      sendAttempts: entry.sendAttempts,
      state: ChatOutboxDataState.values.byName(entry.state.name),
      failureCode: entry.failureCode,
      createdAt: entry.createdAt,
    );
  }

  GroupMmsOutboxReadCursorEntry groupMmsOutboxReadCursorFromDrift(GroupMmsOutboxReadCursorData data) {
    return GroupMmsOutboxReadCursorEntry(
      conversationId: data.conversationId,
      time: DateTime.fromMicrosecondsSinceEpoch(data.timestampUsec),
      sendAttempts: data.sendAttempts,
    );
  }

  GroupMmsOutboxReadCursorData groupMmsOutboxReadCursorToDrift(GroupMmsOutboxReadCursorEntry entry) {
    return GroupMmsOutboxReadCursorData(
      conversationId: entry.conversationId,
      timestampUsec: entry.time.microsecondsSinceEpoch,
      sendAttempts: entry.sendAttempts,
    );
  }
}
