import 'package:equatable/equatable.dart';

import 'chat_outbox_message_delete_entry.dart';
import 'chat_outbox_message_edit_entry.dart';
import 'chat_outbox_message_entry.dart';

/// A send of the user's that the outbox gave up on, as one bubble shows it:
/// a new message, an edit or a delete. The user sends it again or discards it.
sealed class ChatOutboxFailure extends Equatable {
  const ChatOutboxFailure();

  /// The failed entry among those a bubble carries, if any.
  ///
  /// A delete comes before an edit: once the user asked for the message to go,
  /// the delete is what they wait for. A new message has neither.
  static ChatOutboxFailure? of({
    ChatOutboxMessageEntry? message,
    ChatOutboxMessageEditEntry? edit,
    ChatOutboxMessageDeleteEntry? delete,
  }) {
    if (delete != null && delete.isFailed) return ChatOutboxDeleteFailure(delete);
    if (edit != null && edit.isFailed) return ChatOutboxEditFailure(edit);
    if (message != null && message.isFailed) return ChatOutboxMessageFailure(message);
    return null;
  }
}

final class ChatOutboxMessageFailure extends ChatOutboxFailure {
  const ChatOutboxMessageFailure(this.entry);

  final ChatOutboxMessageEntry entry;

  @override
  List<Object?> get props => [entry];
}

final class ChatOutboxEditFailure extends ChatOutboxFailure {
  const ChatOutboxEditFailure(this.entry);

  final ChatOutboxMessageEditEntry entry;

  @override
  List<Object?> get props => [entry];
}

final class ChatOutboxDeleteFailure extends ChatOutboxFailure {
  const ChatOutboxDeleteFailure(this.entry);

  final ChatOutboxMessageDeleteEntry entry;

  @override
  List<Object?> get props => [entry];
}
