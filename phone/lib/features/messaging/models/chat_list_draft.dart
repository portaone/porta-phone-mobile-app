import 'package:equatable/equatable.dart';

import 'package:webtrit_phone/models/models.dart';

/// A first message to a participant with no chat yet, listed on top of the
/// chats tab until it goes out, as [SmsListDraft] is for SMS: before the core
/// makes the chat, this row is the way back to it - to see it go, or to send it
/// again or throw it away once the outbox gave up on it.
final class ChatListDraft extends Equatable {
  const ChatListDraft(this.entry);

  final ChatOutboxMessageEntry entry;

  String get participantId => entry.participantId!;

  /// The outbox gave up on it: it waits for the user.
  bool get failed => entry.isFailed;

  @override
  List<Object?> get props => [entry];
}
