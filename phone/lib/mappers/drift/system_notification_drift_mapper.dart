import 'package:app_database/app_database.dart' as db;

import 'package:webtrit_phone/models/system_notification.dart';

mixin SystemNotificationDriftMapper {
  SystemNotification systemNotificationFromDrift(db.SystemNotificationData data) {
    return SystemNotification(
      id: data.id,
      title: data.title,
      content: data.content,
      seen: data.seen,
      type: systemNotificationTypeFromDrift(data.type),
      createdAt: DateTime.fromMicrosecondsSinceEpoch(data.createdAtRemoteUsec),
      updatedAt: DateTime.fromMicrosecondsSinceEpoch(data.updatedAtRemoteUsec),
    );
  }

  db.SystemNotificationData systemNotificationToDrift(SystemNotification notification) {
    return db.SystemNotificationData(
      id: notification.id,
      title: notification.title,
      content: notification.content,
      seen: notification.seen,
      type: systemNotificationTypeToDrift(notification.type),
      createdAtRemoteUsec: notification.createdAt.microsecondsSinceEpoch,
      updatedAtRemoteUsec: notification.updatedAt.microsecondsSinceEpoch,
    );
  }

  // Both switches are exhaustive on purpose: a kind added to either enum is a
  // compile error here instead of a value that fails by name at run time.
  SystemNotificationType systemNotificationTypeFromDrift(db.SystemNotificationType type) => switch (type) {
    db.SystemNotificationType.announcement => SystemNotificationType.announcement,
    db.SystemNotificationType.promotion => SystemNotificationType.promotion,
    db.SystemNotificationType.security => SystemNotificationType.security,
    db.SystemNotificationType.system => SystemNotificationType.system,
    db.SystemNotificationType.unrecognized => SystemNotificationType.unrecognized,
  };

  db.SystemNotificationType systemNotificationTypeToDrift(SystemNotificationType type) => switch (type) {
    SystemNotificationType.announcement => db.SystemNotificationType.announcement,
    SystemNotificationType.promotion => db.SystemNotificationType.promotion,
    SystemNotificationType.security => db.SystemNotificationType.security,
    SystemNotificationType.system => db.SystemNotificationType.system,
    SystemNotificationType.unrecognized => db.SystemNotificationType.unrecognized,
  };
}
