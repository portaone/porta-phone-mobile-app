import 'package:equatable/equatable.dart';

import 'sms.dart';

sealed class SmsEvent {
  int get conversationId;

  const SmsEvent();
}

class SmsConversationUpdate extends SmsEvent with Equatable {
  const SmsConversationUpdate(this.conversation);

  final SmsConversation conversation;

  @override
  int get conversationId => conversation.id;

  @override
  List<Object?> get props => [conversation];

  @override
  bool get stringify => true;
}

class SmsConversationRemove extends SmsEvent with Equatable {
  const SmsConversationRemove(this.conversationId);

  @override
  final int conversationId;

  @override
  List<Object?> get props => [conversationId];

  @override
  bool get stringify => true;
}

class SmsMessageUpdate extends SmsEvent with Equatable {
  const SmsMessageUpdate(this.message);

  final SmsMessage message;

  @override
  int get conversationId => message.conversationId;

  @override
  List<Object?> get props => [message];

  @override
  bool get stringify => true;
}

class SmsReadCursorUpdate extends SmsEvent with Equatable {
  const SmsReadCursorUpdate(this.cursor);

  final SmsMessageReadCursor cursor;

  @override
  int get conversationId => cursor.conversationId;

  @override
  List<Object?> get props => [cursor];

  @override
  bool get stringify => true;
}

/// Attachments of stored messages of the conversation are gone, as
/// [ChatAttachmentsRemove] says for a chat: what the device keeps of their
/// files goes too.
class SmsAttachmentsRemove extends SmsEvent with Equatable {
  const SmsAttachmentsRemove(this.conversationId, this.attachmentIds);

  @override
  final int conversationId;
  final List<String> attachmentIds;

  @override
  List<Object?> get props => [conversationId, attachmentIds];

  @override
  bool get stringify => true;
}
