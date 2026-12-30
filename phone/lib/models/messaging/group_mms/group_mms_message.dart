import 'package:equatable/equatable.dart';

import '../attachments/message_attachment.dart';
import '../outbox_thread.dart';

import '../sending.dart';

/// A recipient of the user's own group message, with its delivery status.
class GroupMmsRecipient extends Equatable {
  const GroupMmsRecipient({required this.phoneNumber, required this.sendingStatus, this.sendingFailure});

  final String phoneNumber;
  final SendingStatus sendingStatus;

  /// Why this recipient did not get it; null when the core does not know.
  final DeliveryFailure? sendingFailure;

  @override
  List<Object?> get props => [phoneNumber, sendingStatus, sendingFailure];
}

/// A message of a group MMS conversation. Its recipients are the group's
/// numbers but [fromPhoneNumber]; [sendingStatus] is the whole message's,
/// failed when any recipient failed, and [recipients] each one's, for the
/// user's own messages.
class GroupMmsMessage extends Equatable implements ThreadMessage {
  const GroupMmsMessage({
    required this.id,
    required this.idKey,
    required this.externalId,
    required this.conversationId,
    required this.fromPhoneNumber,
    required this.sendingStatus,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    this.recipients = const [],
    List<MessageAttachment>? attachments = const [],
  }) : knownAttachments = attachments;

  final int id;

  /// The idempotency key the message was sent with; null for a message that
  /// came from outside.
  @override
  final String? idKey;
  final String? externalId;
  final int conversationId;
  final String fromPhoneNumber;
  final SendingStatus sendingStatus;

  /// Each recipient of the user's own message with its status; empty for a
  /// received message and for one the core stored before it kept them.
  final List<GroupMmsRecipient> recipients;
  final String content;
  @override
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// Its files as the core sent them, in their order: empty for a text and
  /// for a deleted message, null when the core said nothing of files, as one
  /// of a release before attachments does. Storing a message with null keeps
  /// the files stored for it, and the repository gives it back with them.
  final List<MessageAttachment>? knownAttachments;

  /// Its files, in their order; none while [knownAttachments] is null.
  List<MessageAttachment> get attachments => knownAttachments ?? const [];

  @override
  List<Object?> get props => [
    id,
    idKey,
    externalId,
    conversationId,
    fromPhoneNumber,
    sendingStatus,
    recipients,
    content,
    createdAt,
    updatedAt,
    deletedAt,
    knownAttachments,
  ];

  // The content is left out on purpose: this text ends up in log lines.
  @override
  String toString() {
    return 'GroupMmsMessage(id: $id, idKey: $idKey, externalId: $externalId, conversationId: $conversationId, fromPhoneNumber: $fromPhoneNumber, sendingStatus: $sendingStatus, recipients: $recipients, createdAt: $createdAt, updatedAt: $updatedAt, deletedAt: $deletedAt, attachments: ${knownAttachments?.length})';
  }
}

extension GroupMmsMessageListExtension on List<GroupMmsMessage> {
  /// Merges a real-time update into a list kept newest first, as
  /// [SmsMessageListExtension.mergeUpdateWith] does for SMS.
  List<GroupMmsMessage> mergeUpdateWith(GroupMmsMessage message) {
    if (isEmpty) return [message];

    final index = indexWhere((m) => m.id == message.id);
    if (index != -1) return List.of(this)..[index] = message;

    if (message.createdAt.isAfter(first.createdAt)) return [message, ...this];

    // An update of a message older than the loaded history is left for the
    // history to bring.
    if (message.createdAt.isAfter(last.createdAt)) {
      return [...this, message]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    return this;
  }
}
