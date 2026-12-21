import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:webtrit_callkeep_platform_interface/webtrit_callkeep_platform_interface.dart';

/// The texts of the Android call notifications.
class CallkeepNotifications {
  /// The singleton constructor of [CallkeepNotifications].
  factory CallkeepNotifications() => _instance;

  CallkeepNotifications._();

  static final _instance = CallkeepNotifications._();

  /// The [WebtritCallkeepPlatform] instance used to perform platform specific operations.
  static WebtritCallkeepPlatform get platform => WebtritCallkeepPlatform.instance;

  /// Gives the call notifications the [texts] of the language the app shows; see
  /// [CallkeepNotificationTexts]. Call it again whenever that language changes. Does nothing on
  /// other platforms, whose call screens belong to the system.
  Future<void> setTexts(CallkeepNotificationTexts texts) {
    if (kIsWeb || !Platform.isAndroid) {
      return Future.value();
    }

    return platform.setNotificationTexts(texts);
  }
}
