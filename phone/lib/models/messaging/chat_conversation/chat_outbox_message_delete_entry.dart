import 'package:equatable/equatable.dart';

import 'chat_outbox_message_entry.dart';

class ChatOutboxMessageDeleteEntry extends Equatable {
  final int id;
  final String idKey;
  final int chatId;
  final int sendAttempts;
  final ChatOutboxState state;

  const ChatOutboxMessageDeleteEntry({
    required this.id,
    required this.idKey,
    required this.chatId,
    this.sendAttempts = 0,
    this.state = ChatOutboxState.pending,
  });

  @override
  List<Object?> get props => [id, idKey, chatId, sendAttempts, state];

  @override
  bool get stringify => true;

  ChatOutboxMessageDeleteEntry copyWith({
    int? id,
    String? idKey,
    int? chatId,
    int? sendAttempts,
    ChatOutboxState? state,
  }) {
    return ChatOutboxMessageDeleteEntry(
      id: id ?? this.id,
      idKey: idKey ?? this.idKey,
      chatId: chatId ?? this.chatId,
      sendAttempts: sendAttempts ?? this.sendAttempts,
      state: state ?? this.state,
    );
  }

  ChatOutboxMessageDeleteEntry incAttempts() {
    return copyWith(sendAttempts: sendAttempts + 1);
  }

  /// Every automatic attempt was spent or the server refused it for good: the
  /// entry waits for the user to retry or discard it.
  bool get isFailed => state == ChatOutboxState.failed;

  /// A copy the worker leaves alone until the user acts on it.
  ChatOutboxMessageDeleteEntry toFailed() => copyWith(state: ChatOutboxState.failed);

  /// A copy the worker picks up again, with a fresh set of attempts.
  ChatOutboxMessageDeleteEntry retry() => copyWith(state: ChatOutboxState.pending, sendAttempts: 0);

  @override
  String toString() {
    return 'ChatOutboxMessageDeleteEntry(id: $id, idKey: $idKey, chatId: $chatId, sendAttempts: $sendAttempts, state: $state)';
  }
}
