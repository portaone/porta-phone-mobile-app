import 'package:equatable/equatable.dart';

import '../attachments/outbox_attachment.dart';
import '../chat_conversation/chat_outbox_message_entry.dart';
import '../outbox_thread.dart';
import 'sms_message.dart';

class SmsOutboxMessageEntry extends Equatable implements ThreadOutboxEntry {
  @override
  final String idKey;
  final String fromPhoneNumber;
  final String toPhoneNumber;
  final String content;

  /// recipientId should be removed as soon as possible when backend will be ready
  /// to avoid unsecurity bullshit from the backend side
  final String? recepientId;
  final int? conversationId;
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

  /// The files it carries, with how far each has come: rows of their own,
  /// read with the entry and never written with it, as
  /// [ChatOutboxMessageEntry.attachments].
  @override
  final List<OutboxAttachment> attachments;

  const SmsOutboxMessageEntry({
    required this.idKey,
    required this.fromPhoneNumber,
    required this.toPhoneNumber,
    required this.content,
    this.recepientId,
    this.conversationId,
    this.sendAttempts = 0,
    this.state = ChatOutboxState.pending,
    this.failureCode,
    this.createdAt,
    this.attachments = const [],
  });

  @override
  List<Object?> get props => [
    idKey,
    fromPhoneNumber,
    toPhoneNumber,
    content,
    recepientId,
    conversationId,
    sendAttempts,
    state,
    failureCode,
    createdAt,
    attachments,
  ];

  @override
  bool get stringify => true;

  SmsOutboxMessageEntry copyWith({
    String? idKey,
    String? fromPhoneNumber,
    String? toPhoneNumber,
    String? content,
    String? recepientId,
    int? conversationId,
    int? sendAttempts,
    ChatOutboxState? state,
    DateTime? createdAt,
    List<OutboxAttachment>? attachments,
  }) {
    return SmsOutboxMessageEntry(
      idKey: idKey ?? this.idKey,
      fromPhoneNumber: fromPhoneNumber ?? this.fromPhoneNumber,
      toPhoneNumber: toPhoneNumber ?? this.toPhoneNumber,
      content: content ?? this.content,
      recepientId: recepientId ?? this.recepientId,
      conversationId: conversationId ?? this.conversationId,
      sendAttempts: sendAttempts ?? this.sendAttempts,
      state: state ?? this.state,
      createdAt: createdAt ?? this.createdAt,
      attachments: attachments ?? this.attachments,
      // Set only by toFailed and retry: any other change keeps the refusal.
      failureCode: failureCode,
    );
  }

  SmsOutboxMessageEntry incAttempt() {
    return copyWith(sendAttempts: sendAttempts + 1);
  }

  /// Every automatic attempt was spent or the server refused it for good: the
  /// entry waits for the user to retry or discard it.
  @override
  bool get isFailed => state == ChatOutboxState.failed;

  /// A copy the worker leaves alone until the user acts on it; [code] is the
  /// core's refusal, when it refused it.
  SmsOutboxMessageEntry toFailed([String? code]) => _settled(ChatOutboxState.failed, code, sendAttempts, createdAt);

  /// A copy the worker picks up again, with a fresh set of attempts, sent
  /// [now]: should it fail again, it stays at the time of this send.
  SmsOutboxMessageEntry retry([DateTime? now]) => _settled(ChatOutboxState.pending, null, 0, now ?? DateTime.now());

  SmsOutboxMessageEntry _settled(ChatOutboxState state, String? failureCode, int sendAttempts, DateTime? createdAt) {
    return SmsOutboxMessageEntry(
      idKey: idKey,
      fromPhoneNumber: fromPhoneNumber,
      toPhoneNumber: toPhoneNumber,
      content: content,
      recepientId: recepientId,
      conversationId: conversationId,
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
    return 'SmsOutboxMessageEntry(idKey: $idKey, fromPhoneNumber: $fromPhoneNumber, toPhoneNumber: $toPhoneNumber, recepientId: $recepientId, conversationId: $conversationId, sendAttempts: $sendAttempts, state: $state, failureCode: $failureCode)';
  }
}

extension SmsThreadRowSender on OutboxThreadRow<SmsMessage, SmsOutboxMessageEntry> {
  /// Who wrote it: the sender of a stored message or of the user's failed send.
  String get senderNumber => message?.fromPhoneNumber ?? outbox!.fromPhoneNumber;
}
