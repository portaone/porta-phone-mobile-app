import 'package:equatable/equatable.dart';

import 'conversation_kind.dart';

class ActiveMessagePush extends Equatable {
  final String notificationId;

  /// The kind of conversation [messageId] and [conversationId] are of.
  final ConversationKind kind;
  final int messageId;
  final int conversationId;
  final String title;
  final String body;
  final DateTime time;

  const ActiveMessagePush({
    required this.notificationId,
    required this.kind,
    required this.messageId,
    required this.conversationId,
    required this.title,
    required this.body,
    required this.time,
  });

  /// The id the platform keys a shown notification of message [messageId] by.
  /// Messages of different kinds can share an id, and a notification shown
  /// under the id of another would replace it; the kind takes the low two
  /// bits. The platform takes a 32-bit id, so the message id wraps after 2^29,
  /// where two notifications could meet again - harmless, they are dismissed
  /// by their content.
  static int localPushId(ConversationKind kind, int messageId) => (messageId % 0x20000000) * 4 + kind.index;

  @override
  List<Object?> get props => [notificationId, kind, messageId, conversationId, title, body, time];

  @override
  String toString() {
    return 'ActiveMessagePush(notificationId: $notificationId, kind: $kind, messageId: $messageId, conversationId: $conversationId, title: $title, body: $body, time: $time)';
  }
}
