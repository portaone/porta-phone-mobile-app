part of 'group_mms_conversation_cubit.dart';

enum GroupMmsConversationStatus { loading, ready, error, left }

@freezed
class GroupMmsConversationState with _$GroupMmsConversationState {
  const GroupMmsConversationState({
    required this.numbers,
    this.status = GroupMmsConversationStatus.loading,
    this.conversation,
    this.messages = const [],
    this.outboxMessages = const [],
    this.readCursors = const [],
    this.fetchingHistory = false,
    this.historyEndReached = false,
    this.busy = false,
  });

  /// Every number of the group, ours included: of the stored conversation, or
  /// of the one a first message is being written to.
  final List<String> numbers;

  final GroupMmsConversationStatus status;

  /// Null until the group exists on the core: a new group is made by its
  /// first message.
  final GroupMmsConversation? conversation;

  /// Newest first.
  final List<GroupMmsMessage> messages;

  /// What the user wrote here and the outbox has not sent yet.
  final List<GroupMmsOutboxMessageEntry> outboxMessages;

  final List<GroupMmsMessageReadCursor> readCursors;

  final bool fetchingHistory;
  final bool historyEndReached;

  /// A request on the group (mute, delete) is on its way.
  final bool busy;

  /// The group cannot be replied to: more recipients than the provider takes.
  bool get readOnly => conversation?.readOnly ?? false;
}
