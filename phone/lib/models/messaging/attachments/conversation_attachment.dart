import 'package:equatable/equatable.dart';

import 'attachment_kind.dart';
import 'message_attachment.dart';

/// An attachment of a conversation as the list of all its files gives it:
/// the file, and the message it came in by its id and time. It is read from
/// the core page by page and is not stored.
class ConversationAttachment extends Equatable {
  const ConversationAttachment({required this.messageId, required this.createdAt, required this.attachment});

  final int messageId;

  /// The time of the message; the attachments of one message share it.
  final DateTime createdAt;

  final MessageAttachment attachment;

  @override
  List<Object?> get props => [messageId, createdAt, attachment];
}

/// The kinds each tab of the media of a conversation asks for.
///
/// Voice messages are on neither: they are remarks of the talk, not material
/// to come back to.
enum ConversationAttachmentsTab {
  /// Pictures and videos, as a grid of tiles.
  media([AttachmentKind.image, AttachmentKind.video]),

  /// Documents, voice messages, sounds, contacts and other files, as a list.
  files([
    AttachmentKind.document,
    AttachmentKind.voice,
    AttachmentKind.audio,
    AttachmentKind.contact,
    AttachmentKind.file,
  ]);

  const ConversationAttachmentsTab(this.kinds);

  final List<AttachmentKind> kinds;
}
