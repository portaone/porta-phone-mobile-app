import '../conversation_kind.dart';
import 'outbox_attachment.dart';

/// A file of a message not sent yet, with the message it belongs to: which
/// kind of conversation and which outbox entry.
///
/// Not an outbox entry: the entry is the message, named by [entryKey].
class OutboxFile {
  const OutboxFile({required this.file, required this.kind, required this.entryKey});

  final OutboxAttachment file;
  final ConversationKind kind;

  /// The idempotency key of its outbox entry.
  final String entryKey;

  /// Whether [other] is a file of the same message.
  bool sameMessage(OutboxFile other) => kind == other.kind && entryKey == other.entryKey;
}
