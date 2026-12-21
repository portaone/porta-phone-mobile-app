import 'package:equatable/equatable.dart';

import '../chat_conversation/chat_outbox_message_entry.dart';

class SmsOutboxMessageDeleteEntry extends Equatable {
  final int id;
  final String idKey;
  final int conversationId;
  final int sendAttempts;
  final ChatOutboxState state;

  const SmsOutboxMessageDeleteEntry({
    required this.id,
    required this.idKey,
    required this.conversationId,
    this.sendAttempts = 0,
    this.state = ChatOutboxState.pending,
  });

  @override
  List<Object?> get props => [id, idKey, conversationId, sendAttempts, state];

  @override
  bool get stringify => true;

  SmsOutboxMessageDeleteEntry copyWith({
    int? id,
    String? idKey,
    int? conversationId,
    int? sendAttempts,
    ChatOutboxState? state,
  }) {
    return SmsOutboxMessageDeleteEntry(
      id: id ?? this.id,
      idKey: idKey ?? this.idKey,
      conversationId: conversationId ?? this.conversationId,
      sendAttempts: sendAttempts ?? this.sendAttempts,
      state: state ?? this.state,
    );
  }

  SmsOutboxMessageDeleteEntry incAttempts() {
    return copyWith(sendAttempts: sendAttempts + 1);
  }

  /// Every automatic attempt was spent or the server refused it for good: the
  /// delete waits for the user to retry or discard it.
  bool get isFailed => state == ChatOutboxState.failed;

  SmsOutboxMessageDeleteEntry toFailed() => copyWith(state: ChatOutboxState.failed);

  SmsOutboxMessageDeleteEntry retry() => copyWith(state: ChatOutboxState.pending, sendAttempts: 0);
}
