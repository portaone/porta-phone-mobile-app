import 'package:freezed_annotation/freezed_annotation.dart';

part 'system_notification.freezed.dart';

part 'system_notification.g.dart';

/// The kind of a system notification as the backend reports it.
///
/// `unrecognized` is the landing place for a kind this build does not know.
/// The backend may add kinds after a build is released, and the updates feed
/// is read a page at a time: one value that fails to decode would fail the
/// whole page, the sync would ask for the same page again on every cycle, and
/// no later notification would ever reach the device.
@JsonEnum(fieldRename: FieldRename.snake)
enum SystemNotificationType { announcement, promotion, security, system, unrecognized }

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SystemNotification with _$SystemNotification {
  const SystemNotification({
    required this.id,
    required this.title,
    required this.content,
    required this.seen,
    required this.type,
    required this.createdAt,
    required this.updatedAt,
    this.readAt,
    this.deletedAt,
  });

  final int id;

  final String title;

  final String content;

  final bool seen;

  @JsonKey(unknownEnumValue: SystemNotificationType.unrecognized)
  final SystemNotificationType type;

  final DateTime createdAt;

  final DateTime updatedAt;

  final DateTime? readAt;

  /// Set on a notification the backend has deleted. Only the updates feed
  /// returns one, and only when asked to; its title and content are blank.
  final DateTime? deletedAt;

  factory SystemNotification.fromJson(Map<String, Object?> json) => _$SystemNotificationFromJson(json);

  Map<String, Object?> toJson() => _$SystemNotificationToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SystemNotificationResponce with _$SystemNotificationResponce {
  const SystemNotificationResponce({required this.items});

  final List<SystemNotification> items;

  factory SystemNotificationResponce.fromJson(Map<String, Object?> json) => _$SystemNotificationResponceFromJson(json);

  Map<String, Object?> toJson() => _$SystemNotificationResponceToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SystemNotificationsDeleteResponse with _$SystemNotificationsDeleteResponse {
  const SystemNotificationsDeleteResponse({required this.deletedIds});

  final List<int> deletedIds;

  factory SystemNotificationsDeleteResponse.fromJson(Map<String, Object?> json) =>
      _$SystemNotificationsDeleteResponseFromJson(json);

  Map<String, Object?> toJson() => _$SystemNotificationsDeleteResponseToJson(this);
}
