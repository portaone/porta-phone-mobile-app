import 'package:equatable/equatable.dart';

import 'group_mms.dart';

/// What changed in the stored group MMS conversations, for the screens that
/// show them and the push service that dismisses their notifications.
sealed class GroupMmsEvent with Equatable {
  const GroupMmsEvent();

  int get conversationId;

  @override
  bool get stringify => true;
}

class GroupMmsConversationUpdate extends GroupMmsEvent {
  const GroupMmsConversationUpdate(this.conversation);

  final GroupMmsConversation conversation;

  @override
  int get conversationId => conversation.id;

  @override
  List<Object?> get props => [conversation];
}

class GroupMmsConversationRemove extends GroupMmsEvent {
  const GroupMmsConversationRemove(this.conversationId);

  @override
  final int conversationId;

  @override
  List<Object?> get props => [conversationId];
}

/// The user deleted the conversation for themselves: its history up to
/// [clearedBefore] is gone, the conversation itself stays for a newer message.
class GroupMmsConversationCleared extends GroupMmsEvent {
  const GroupMmsConversationCleared(this.conversationId, this.clearedBefore);

  @override
  final int conversationId;

  final DateTime clearedBefore;

  @override
  List<Object?> get props => [conversationId, clearedBefore];
}

class GroupMmsMessageUpdate extends GroupMmsEvent {
  const GroupMmsMessageUpdate(this.message);

  final GroupMmsMessage message;

  @override
  int get conversationId => message.conversationId;

  @override
  List<Object?> get props => [message];
}

class GroupMmsReadCursorUpdate extends GroupMmsEvent {
  const GroupMmsReadCursorUpdate(this.cursor);

  final GroupMmsMessageReadCursor cursor;

  @override
  int get conversationId => cursor.conversationId;

  @override
  List<Object?> get props => [cursor];
}

/// Attachments of stored messages of the group are gone, as
/// [ChatAttachmentsRemove] says for a chat: what the device keeps of their
/// files goes too.
class GroupMmsAttachmentsRemove extends GroupMmsEvent {
  const GroupMmsAttachmentsRemove(this.conversationId, this.attachmentIds);

  @override
  final int conversationId;
  final List<String> attachmentIds;

  @override
  List<Object?> get props => [conversationId, attachmentIds];
}
