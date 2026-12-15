import 'package:equatable/equatable.dart';

import 'conversation_kind.dart';

/// What is done to a conversation as a whole.
enum ConversationOutboxActionType {
  /// Deleted for the user: a chat, an SMS conversation.
  delete,

  /// Left: a group chat the user is a member of but does not own.
  leave,

  /// Cleared for the user: a group MMS conversation's "Delete for me".
  clear,
}

/// A delete, leave or clear of a whole conversation, queued until the core can
/// be told. The conversation is out of the list from the moment it is queued.
class ConversationOutboxAction extends Equatable {
  const ConversationOutboxAction({
    required this.kind,
    required this.conversationId,
    required this.action,
    this.sendAttempts = 0,
  });

  final ConversationKind kind;
  final int conversationId;
  final ConversationOutboxActionType action;
  final int sendAttempts;

  ConversationOutboxAction incAttempt() => ConversationOutboxAction(
    kind: kind,
    conversationId: conversationId,
    action: action,
    sendAttempts: sendAttempts + 1,
  );

  @override
  List<Object?> get props => [kind, conversationId, action, sendAttempts];
}

extension ConversationOutboxActions on Iterable<ConversationOutboxAction> {
  /// The ids of the conversations of [kind] with an action queued.
  Set<int> idsOf(ConversationKind kind) => {
    for (final action in this)
      if (action.kind == kind) action.conversationId,
  };
}
