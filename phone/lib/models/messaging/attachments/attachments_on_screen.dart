import 'package:equatable/equatable.dart';

import '../conversation_kind.dart';
import 'message_attachment.dart';

/// An attachment whose tile is on screen, with what decides what is fetched
/// of it: the attachment itself (its kind, size, whether the core has a
/// thumbnail of it) and the conversation and time of its message.
class AttachmentOnScreen extends Equatable {
  const AttachmentOnScreen({required this.attachment, required this.conversation, required this.sentAt});

  final MessageAttachment attachment;
  final ConversationKind conversation;
  final DateTime sentAt;

  String get id => attachment.id;

  @override
  List<Object?> get props => [attachment, conversation, sentAt];
}

/// A conversation whose row is on screen in a list of conversations.
typedef ConversationOnScreen = ({ConversationKind kind, int id});

/// What of the messages is on screen now: the attachments whose tiles are
/// built in an open conversation, and the conversations whose rows are built
/// in a list. A list builds its items a little ahead of what it shows, so
/// "built" is "on screen, with a small margin".
class AttachmentsOnScreen extends Equatable {
  const AttachmentsOnScreen({this.attachments = const {}, this.conversations = const {}});

  static const empty = AttachmentsOnScreen();

  /// By the id of the attachment.
  final Map<String, AttachmentOnScreen> attachments;
  final Set<ConversationOnScreen> conversations;

  @override
  List<Object?> get props => [attachments, conversations];
}
