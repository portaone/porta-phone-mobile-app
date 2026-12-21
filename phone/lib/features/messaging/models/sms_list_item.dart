import 'package:equatable/equatable.dart';

import 'package:webtrit_phone/models/models.dart';

/// One row of the SMS tab's list: a conversation with its newest message.
sealed class SmsListItem extends Equatable {
  const SmsListItem();

  /// The numbers of the conversation, ours included.
  Iterable<String> get phoneNumbers;

  /// The text of the newest message, if there is one.
  String? get lastText;

  /// What the list is sorted by: the newest message, or when the conversation
  /// changed.
  DateTime get activity;

  /// Newest first.
  static int byActivity(SmsListItem a, SmsListItem b) => b.activity.compareTo(a.activity);
}

final class SmsListConversation extends SmsListItem {
  const SmsListConversation(this.conversation, this.lastMessage);

  final SmsConversation conversation;
  final SmsMessage? lastMessage;

  @override
  Iterable<String> get phoneNumbers => [conversation.firstPhoneNumber, conversation.secondPhoneNumber];

  @override
  String? get lastText => lastMessage?.content;

  @override
  DateTime get activity => lastMessage?.createdAt ?? conversation.updatedAt;

  @override
  List<Object?> get props => [conversation, lastMessage];
}

final class SmsListGroup extends SmsListItem {
  const SmsListGroup(this.conversation, this.lastMessage);

  final GroupMmsConversation conversation;
  final GroupMmsMessage? lastMessage;

  @override
  Iterable<String> get phoneNumbers => conversation.phoneNumbers;

  @override
  String? get lastText => lastMessage?.content;

  @override
  DateTime get activity => lastMessage?.createdAt ?? conversation.updatedAt;

  @override
  List<Object?> get props => [conversation, lastMessage];
}

/// A first message to numbers that have no conversation yet, listed on top of
/// the SMS tab until it goes out: before the core makes the conversation, this
/// row is the way back to it - to see it go, or to send it again or throw it
/// away once the outbox gave up on it.
sealed class SmsListDraft extends Equatable {
  const SmsListDraft();

  /// The numbers it goes between, ours included.
  List<String> get phoneNumbers;

  String get content;

  /// Its files, by which a message of files alone is said.
  List<OutboxAttachment> get attachments;

  /// The outbox gave up on it: it waits for the user.
  bool get failed;
}

final class SmsListSmsDraft extends SmsListDraft {
  const SmsListSmsDraft(this.entry);

  final SmsOutboxMessageEntry entry;

  @override
  List<String> get phoneNumbers => [entry.fromPhoneNumber, entry.toPhoneNumber];

  @override
  String get content => entry.content;

  @override
  List<OutboxAttachment> get attachments => entry.attachments;

  @override
  bool get failed => entry.isFailed;

  @override
  List<Object?> get props => [entry];
}

final class SmsListGroupDraft extends SmsListDraft {
  const SmsListGroupDraft(this.entry);

  final GroupMmsOutboxMessageEntry entry;

  @override
  List<String> get phoneNumbers => entry.phoneNumbers;

  @override
  String get content => entry.content;

  @override
  List<OutboxAttachment> get attachments => entry.attachments;

  @override
  bool get failed => entry.isFailed;

  @override
  List<Object?> get props => [entry];
}
