import 'package:equatable/equatable.dart';

import '../attachments/message_attachment.dart';
import '../outbox_thread.dart';
import '../sending.dart';

class SmsMessage extends Equatable implements ThreadMessage {
  final int id;
  @override
  final String idKey;
  final String? externalId;
  final int conversationId;
  final String fromPhoneNumber;
  final String toPhoneNumber;
  final SendingStatus sendingStatus;

  /// Why a message was not delivered; null when the core does not know.
  final DeliveryFailure? sendingFailure;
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

  const SmsMessage({
    required this.id,
    required this.idKey,
    required this.externalId,
    required this.conversationId,
    required this.fromPhoneNumber,
    required this.toPhoneNumber,
    required this.sendingStatus,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    this.sendingFailure,
    List<MessageAttachment>? attachments = const [],
  }) : knownAttachments = attachments;

  @override
  List<Object?> get props => [
    id,
    idKey,
    externalId,
    conversationId,
    fromPhoneNumber,
    toPhoneNumber,
    sendingStatus,
    sendingFailure,
    content,
    createdAt,
    updatedAt,
    deletedAt,
    knownAttachments,
  ];

  // The content is left out on purpose: this text ends up in log lines.
  @override
  String toString() {
    return 'SmsMessage(id: $id, idKey: $idKey, externalId: $externalId, conversationId: $conversationId, fromPhoneNumber: $fromPhoneNumber, toPhoneNumber: $toPhoneNumber, sendingStatus: $sendingStatus, sendingFailure: $sendingFailure, createdAt: $createdAt, updatedAt: $updatedAt, deletedAt: $deletedAt, attachments: ${knownAttachments?.length})';
  }
}

extension SmsMessageListExtension<T extends SmsMessage> on List<T> {
  T findById(int id) => firstWhere((element) => element.id == id);

  List<T> mergeWith(T message) {
    final newList = List<T>.from(this);

    final index = newList.indexWhere((element) => element.id == message.id);
    if (index == -1) {
      newList.add(message);
    } else {
      newList[index] = message;
    }
    return newList;
  }

  /// Merge the real-time message update(new,edit,viewed) with the list of messages in a view
  List<T> mergeUpdateWith(T message) {
    final newList = List<T>.from(this);

    // If empty list, return the message
    if (newList.isEmpty) return [message];

    // If the message is an update, replace the old message in the list
    final index = newList.indexWhere((m) => m.id == message.id);
    if (index != -1) {
      newList[index] = message;
      return newList;
    }

    // If the message is a new message, add it to the head of the list
    if (message.createdAt.isAfter(newList.first.createdAt)) {
      return [message, ...newList];
    }

    // If the message is an update for a message that is not included in the list,
    // skip it if the message is older than the last message in the list (views,edits,replies of non-fetched history)
    // otherwise, add and sort the list
    if (message.createdAt.isAfter(newList.last.createdAt)) {
      newList.add(message);
      newList.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return newList;
    }

    return this;
  }
}
