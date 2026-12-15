import 'package:equatable/equatable.dart';

import '../outbox_thread.dart';

import '../sms_conversation/sms_message.dart';

/// A message of a group MMS conversation. Its recipients are the group's
/// numbers but [fromPhoneNumber]; [sendingStatus] is one for all of them,
/// failed when any recipient failed.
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
  });

  final int id;

  /// The idempotency key the message was sent with; null for a message that
  /// came from outside.
  @override
  final String? idKey;
  final String? externalId;
  final int conversationId;
  final String fromPhoneNumber;
  final SmsSendingStatus sendingStatus;
  final String content;
  @override
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  @override
  List<Object?> get props => [
    id,
    idKey,
    externalId,
    conversationId,
    fromPhoneNumber,
    sendingStatus,
    content,
    createdAt,
    updatedAt,
    deletedAt,
  ];

  @override
  bool get stringify => true;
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
