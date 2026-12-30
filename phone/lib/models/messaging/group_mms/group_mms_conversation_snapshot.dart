import 'package:equatable/equatable.dart';

import '../notification_mute.dart';

import 'group_mms_conversation.dart';

/// A group as `group_mms:conversation:get` returns it, with the parts of the
/// reply that are the asking user's own, stored apart from the conversation.
class GroupMmsConversationSnapshot extends Equatable {
  const GroupMmsConversationSnapshot({required this.conversation, required this.mute, required this.clearedBefore});

  final GroupMmsConversation conversation;

  /// The asking user's mute, or null when the core did not say.
  final NotificationMute? mute;

  /// The user's "delete": history up to this moment is hidden for them only.
  final DateTime? clearedBefore;

  @override
  List<Object?> get props => [conversation, mute, clearedBefore];

  @override
  bool get stringify => true;
}
