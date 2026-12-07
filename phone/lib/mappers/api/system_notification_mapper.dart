import 'package:api/api.dart' as api;

import 'package:webtrit_phone/models/models.dart';

mixin SystemNotificationApiMapper {
  SystemNotification systemNotificationFromApi(api.SystemNotification systemInfo) {
    return SystemNotification(
      id: systemInfo.id,
      title: systemInfo.title,
      content: systemInfo.content,
      seen: systemInfo.seen,
      type: systemNotificationTypeFromApi(systemInfo.type),
      createdAt: systemInfo.createdAt,
      updatedAt: systemInfo.updatedAt,
      deletedAt: systemInfo.deletedAt,
    );
  }

  // Exhaustive on purpose: a kind added to the wire enum is a compile error
  // here, not a value that silently lands somewhere else.
  SystemNotificationType systemNotificationTypeFromApi(api.SystemNotificationType type) => switch (type) {
    api.SystemNotificationType.announcement => SystemNotificationType.announcement,
    api.SystemNotificationType.promotion => SystemNotificationType.promotion,
    api.SystemNotificationType.security => SystemNotificationType.security,
    api.SystemNotificationType.system => SystemNotificationType.system,
    api.SystemNotificationType.unrecognized => SystemNotificationType.unrecognized,
  };
}
