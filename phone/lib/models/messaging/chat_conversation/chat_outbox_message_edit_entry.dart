import 'package:equatable/equatable.dart';

import 'chat_outbox_message_entry.dart';

class ChatOutboxMessageEditEntry extends Equatable {
  final int id;
  final String idKey;
  final int chatId;
  final String newContent;
  final int sendAttempts;
  final ChatOutboxState state;

  const ChatOutboxMessageEditEntry({
    required this.id,
    required this.idKey,
    required this.chatId,
    required this.newContent,
    this.sendAttempts = 0,
    this.state = ChatOutboxState.pending,
  });

  @override
  List<Object?> get props => [id, idKey, chatId, newContent, sendAttempts, state];

  @override
  bool get stringify => true;

  ChatOutboxMessageEditEntry copyWith({
    int? id,
    String? idKey,
    int? chatId,
    String? newContent,
    int? sendAttempts,
    ChatOutboxState? state,
  }) {
    return ChatOutboxMessageEditEntry(
      id: id ?? this.id,
      idKey: idKey ?? this.idKey,
      chatId: chatId ?? this.chatId,
      newContent: newContent ?? this.newContent,
      sendAttempts: sendAttempts ?? this.sendAttempts,
      state: state ?? this.state,
    );
  }

  ChatOutboxMessageEditEntry incAttempts() {
    return copyWith(sendAttempts: sendAttempts + 1);
  }

  /// Every automatic attempt was spent or the server refused it for good: the
  /// entry waits for the user to retry or discard it.
  bool get isFailed => state == ChatOutboxState.failed;

  /// A copy the worker leaves alone until the user acts on it.
  ChatOutboxMessageEditEntry toFailed() => copyWith(state: ChatOutboxState.failed);

  /// A copy the worker picks up again, with a fresh set of attempts.
  ChatOutboxMessageEditEntry retry() => copyWith(state: ChatOutboxState.pending, sendAttempts: 0);

  // The new content is left out on purpose: this text ends up in log lines and error reports.
  @override
  String toString() {
    return 'ChatOutboxMessageEditEntry(id: $id, idKey: $idKey, chatId: $chatId, sendAttempts: $sendAttempts, state: $state)';
  }
}
