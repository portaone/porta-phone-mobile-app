import 'package:equatable/equatable.dart';

import '../attachments/outbox_attachment.dart';
import '../chat_conversation/chat_outbox_message_entry.dart';
import '../outbox_thread.dart';
import 'group_mms_message.dart';

/// A group message written and not sent yet. Without [conversationId] it is the
/// first message to a new set of numbers: the core finds or makes the group of
/// [fromPhoneNumber] and [toPhoneNumbers] when it takes it.
class GroupMmsOutboxMessageEntry extends Equatable implements ThreadOutboxEntry {
  const GroupMmsOutboxMessageEntry({
    required this.idKey,
    required this.fromPhoneNumber,
    required this.toPhoneNumbers,
    required this.content,
    this.conversationId,
    this.sendAttempts = 0,
    this.state = ChatOutboxState.pending,
    this.failureCode,
    this.createdAt,
    this.attachments = const [],
  });

  @override
  final String idKey;
  final String fromPhoneNumber;

  /// The recipients, sorted.
  final List<String> toPhoneNumbers;
  final String content;
  final int? conversationId;
  @override
  final int sendAttempts;

  final ChatOutboxState state;

  @override
  final String? failureCode;

  /// When the user sent it, by the device's clock: a failed message stays in
  /// the conversation at this time.
  @override
  final DateTime? createdAt;

  /// The files it carries, with how far each has come: rows of their own,
  /// read with the entry and never written with it, as
  /// [ChatOutboxMessageEntry.attachments].
  @override
  final List<OutboxAttachment> attachments;

  /// The core refused it or the outbox gave up: it waits for the user to send
  /// it again or discard it, and the worker leaves it alone.
  @override
  bool get isFailed => state == ChatOutboxState.failed;

  /// Every number of the group this entry is for, the sender's included.
  List<String> get phoneNumbers => [fromPhoneNumber, ...toPhoneNumbers];

  GroupMmsOutboxMessageEntry copyWith({
    String? content,
    int? conversationId,
    int? sendAttempts,
    DateTime? createdAt,
    List<OutboxAttachment>? attachments,
  }) {
    return GroupMmsOutboxMessageEntry(
      idKey: idKey,
      fromPhoneNumber: fromPhoneNumber,
      toPhoneNumbers: toPhoneNumbers,
      content: content ?? this.content,
      conversationId: conversationId ?? this.conversationId,
      sendAttempts: sendAttempts ?? this.sendAttempts,
      state: state,
      failureCode: failureCode,
      createdAt: createdAt ?? this.createdAt,
      attachments: attachments ?? this.attachments,
    );
  }

  GroupMmsOutboxMessageEntry incAttempt() => copyWith(sendAttempts: sendAttempts + 1);

  /// A copy the worker leaves alone until the user acts on it; [code] is the
  /// core's refusal, when it refused it.
  GroupMmsOutboxMessageEntry toFailed([String? code]) =>
      _settled(ChatOutboxState.failed, code, sendAttempts, createdAt);

  /// A copy the worker sends again, with a fresh set of attempts, sent [now].
  /// The same idempotency key, so a send the core did take is not stored twice.
  GroupMmsOutboxMessageEntry retry([DateTime? now]) =>
      _settled(ChatOutboxState.pending, null, 0, now ?? DateTime.now());

  GroupMmsOutboxMessageEntry _settled(
    ChatOutboxState state,
    String? failureCode,
    int sendAttempts,
    DateTime? createdAt,
  ) {
    return GroupMmsOutboxMessageEntry(
      idKey: idKey,
      fromPhoneNumber: fromPhoneNumber,
      toPhoneNumbers: toPhoneNumbers,
      content: content,
      conversationId: conversationId,
      sendAttempts: sendAttempts,
      state: state,
      failureCode: failureCode,
      createdAt: createdAt,
      attachments: attachments,
    );
  }

  @override
  List<Object?> get props => [
    idKey,
    fromPhoneNumber,
    toPhoneNumbers,
    content,
    conversationId,
    sendAttempts,
    state,
    failureCode,
    createdAt,
    attachments,
  ];

  // The content is left out on purpose: this text ends up in log lines and error reports.
  @override
  String toString() {
    return 'GroupMmsOutboxMessageEntry(idKey: $idKey, fromPhoneNumber: $fromPhoneNumber, toPhoneNumbers: $toPhoneNumbers, conversationId: $conversationId, sendAttempts: $sendAttempts, state: $state, failureCode: $failureCode, createdAt: $createdAt)';
  }
}

extension GroupMmsThreadRowSender on OutboxThreadRow<GroupMmsMessage, GroupMmsOutboxMessageEntry> {
  /// Who wrote it: the sender of a stored message or of the user's failed send.
  String get senderNumber => message?.fromPhoneNumber ?? outbox!.fromPhoneNumber;
}
