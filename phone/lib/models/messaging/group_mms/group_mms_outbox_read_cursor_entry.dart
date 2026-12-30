import 'package:equatable/equatable.dart';

class GroupMmsOutboxReadCursorEntry extends Equatable {
  const GroupMmsOutboxReadCursorEntry({required this.conversationId, required this.time, this.sendAttempts = 0});

  final int conversationId;
  final DateTime time;
  final int sendAttempts;

  GroupMmsOutboxReadCursorEntry incAttempts() {
    return GroupMmsOutboxReadCursorEntry(conversationId: conversationId, time: time, sendAttempts: sendAttempts + 1);
  }

  @override
  List<Object?> get props => [conversationId, time, sendAttempts];

  @override
  bool get stringify => true;
}
