import 'package:equatable/equatable.dart';

import '../attachments/outbox_attachment.dart';
import '../outbox_thread.dart';
import 'chat_message.dart';

/// Where an outbox entry stands: still being sent by the worker, or given up
/// on and left to the user to send again or throw away.
enum ChatOutboxState { pending, failed }

class ChatOutboxMessageEntry extends Equatable implements ThreadOutboxEntry {
  @override
  final String idKey;
  final String content;
  final int? chatId;
  final String? participantId;
  final int? replyToId;
  final int? forwardFromId;
  final String? authorId;
  @override
  final int sendAttempts;
  final ChatOutboxState state;

  @override
  final String? failureCode;

  /// When the user sent it, by the device's clock: a failed message stays in
  /// the conversation at this time. Null for an entry stored before the time
  /// was kept.
  @override
  final DateTime? createdAt;

  /// The files it carries, with how far each has come. They are rows of their
  /// own, written by the attachments outbox worker one at a time, and are read with the
  /// entry: writing the entry never writes them.
  @override
  final List<OutboxAttachment> attachments;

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
    this.failureCode,
    this.createdAt,
    this.attachments = const [],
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
    failureCode,
    createdAt,
    attachments,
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
    DateTime? createdAt,
    List<OutboxAttachment>? attachments,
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
      createdAt: createdAt ?? this.createdAt,
      attachments: attachments ?? this.attachments,
      // Set only by toFailed and retry: any other change keeps the refusal.
      failureCode: failureCode,
    );
  }

  ChatOutboxMessageEntry incAttempt() {
    return copyWith(sendAttempts: sendAttempts + 1);
  }

  /// Every automatic attempt was spent or the server refused it for good: the
  /// entry waits for the user to retry or discard it.
  @override
  bool get isFailed => state == ChatOutboxState.failed;

  /// A copy the worker leaves alone until the user acts on it; [code] is the
  /// core's refusal, when it refused it.
  ChatOutboxMessageEntry toFailed([String? code]) => _settled(ChatOutboxState.failed, code, sendAttempts, createdAt);

  /// A copy the worker picks up again, with a fresh set of attempts, sent
  /// [now]: should it fail again, it stays at the time of this send.
  ChatOutboxMessageEntry retry([DateTime? now]) => _settled(ChatOutboxState.pending, null, 0, now ?? DateTime.now());

  ChatOutboxMessageEntry _settled(ChatOutboxState state, String? failureCode, int sendAttempts, DateTime? createdAt) {
    return ChatOutboxMessageEntry(
      idKey: idKey,
      content: content,
      chatId: chatId,
      participantId: participantId,
      replyToId: replyToId,
      forwardFromId: forwardFromId,
      authorId: authorId,
      sendAttempts: sendAttempts,
      state: state,
      failureCode: failureCode,
      createdAt: createdAt,
      attachments: attachments,
    );
  }

  // The content is left out on purpose: this text ends up in log lines and error reports.
  @override
  String toString() {
    return 'ChatOutboxMessageEntry(idKey: $idKey, chatId: $chatId, participantId: $participantId, replyToId: $replyToId, forwardFromId: $forwardFromId, authorId: $authorId, sendAttempts: $sendAttempts, state: $state, failureCode: $failureCode, createdAt: $createdAt)';
  }
}

extension ChatThreadRowSender on OutboxThreadRow<ChatMessage, ChatOutboxMessageEntry> {
  /// Who wrote it: the sender of a stored message, or [userId] for the user's
  /// own failed send.
  String senderId(String userId) => message?.senderId ?? userId;
}
