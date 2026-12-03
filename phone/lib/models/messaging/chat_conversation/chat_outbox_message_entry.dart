import 'package:equatable/equatable.dart';

/// Where an outbox entry stands: still being sent by the worker, or given up
/// on and left to the user to send again or throw away.
enum ChatOutboxState { pending, failed }

class ChatOutboxMessageEntry extends Equatable {
  final String idKey;
  final String content;
  final int? chatId;
  final String? participantId;
  final int? replyToId;
  final int? forwardFromId;
  final String? authorId;
  final int sendAttempts;
  final ChatOutboxState state;

  const ChatOutboxMessageEntry({
    required this.idKey,
    required this.content,
    this.chatId,
    this.participantId,
    this.replyToId,
    this.forwardFromId,
    this.authorId,
    this.sendAttempts = 0,
    this.state = ChatOutboxState.pending,
  });

  @override
  List<Object?> get props => [
    idKey,
    content,
    chatId,
    participantId,
    replyToId,
    forwardFromId,
    authorId,
    sendAttempts,
    state,
  ];

  @override
  bool get stringify => true;

  ChatOutboxMessageEntry copyWith({
    String? idKey,
    int? chatId,
    String? content,
    String? participantId,
    int? replyToId,
    int? forwardFromId,
    String? authorId,
    int? sendAttempts,
    ChatOutboxState? state,
  }) {
    return ChatOutboxMessageEntry(
      idKey: idKey ?? this.idKey,
      content: content ?? this.content,
      chatId: chatId ?? this.chatId,
      participantId: participantId ?? this.participantId,
      replyToId: replyToId ?? this.replyToId,
      forwardFromId: forwardFromId ?? this.forwardFromId,
      authorId: authorId ?? this.authorId,
      sendAttempts: sendAttempts ?? this.sendAttempts,
      state: state ?? this.state,
    );
  }

  ChatOutboxMessageEntry incAttempt() {
    return copyWith(sendAttempts: sendAttempts + 1);
  }

  /// Every automatic attempt was spent or the server refused it for good: the
  /// entry waits for the user to retry or discard it.
  bool get isFailed => state == ChatOutboxState.failed;

  /// A copy the worker leaves alone until the user acts on it.
  ChatOutboxMessageEntry toFailed() => copyWith(state: ChatOutboxState.failed);

  /// A copy the worker picks up again, with a fresh set of attempts.
  ChatOutboxMessageEntry retry() => copyWith(state: ChatOutboxState.pending, sendAttempts: 0);

  @override
  String toString() {
    return 'ChatOutboxMessageEntry(idKey: $idKey, content: $content, chatId: $chatId, participantId: $participantId, replyToId: $replyToId, forwardFromId: $forwardFromId, authorId: $authorId, sendAttempts: $sendAttempts, state: $state)';
  }
}
