import 'package:equatable/equatable.dart';

class GroupMmsMessageReadCursor extends Equatable {
  const GroupMmsMessageReadCursor({
    required this.conversationId,
    required this.tenantId,
    required this.userId,
    required this.time,
  });

  final int conversationId;

  /// A user is a user id within a tenant: two tenants can hold the same id.
  final String tenantId;
  final String userId;
  final DateTime time;

  @override
  List<Object?> get props => [conversationId, tenantId, userId, time];

  @override
  bool get stringify => true;
}

extension GroupMmsMessageReadCursorListExtension on Iterable<GroupMmsMessageReadCursor> {
  /// How far the user read: their cursor is the one with their id in their
  /// tenant. Where tenants share chats the core keys it by the tenant the group
  /// keeps its chats in, which the app does not know, so a single cursor with
  /// the user's id is taken as theirs.
  DateTime? userReadUntil(String tenantId, String userId) {
    final ofUser = where((c) => c.userId == userId).toList();
    for (final cursor in ofUser) {
      if (cursor.tenantId == tenantId) return cursor.time;
    }
    return ofUser.length == 1 ? ofUser.single.time : null;
  }
}
