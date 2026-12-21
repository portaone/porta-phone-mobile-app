import 'dart:convert';

import 'package:webtrit_phone/models/attachments_settings.dart';

mixin AttachmentsSettingsJsonMapper {
  AttachmentsSettings attachmentsSettingsFromJson(String json) {
    return attachmentsSettingsFromMap(jsonDecode(json) as Map<String, dynamic>);
  }

  String attachmentsSettingsToJson(AttachmentsSettings settings) {
    return jsonEncode(attachmentsSettingsToMap(settings));
  }

  /// A value missing or not a whole number not below 0 takes its default: a
  /// later build may add a value, and a broken one must not turn a limit off.
  AttachmentsSettings attachmentsSettingsFromMap(Map<String, dynamic> map) {
    int? read(String key) {
      final value = map[key];
      return value is int && value >= 0 ? value : null;
    }

    const defaults = AttachmentsSettings();
    return AttachmentsSettings(
      wifiLimitMb: read('wifi_limit_mb') ?? defaults.wifiLimitMb,
      mobileLimitMb: read('mobile_limit_mb') ?? defaults.mobileLimitMb,
      keepDays: read('keep_days') ?? defaults.keepDays,
      cacheLimitMb: read('cache_limit_mb') ?? defaults.cacheLimitMb,
    );
  }

  Map<String, dynamic> attachmentsSettingsToMap(AttachmentsSettings settings) {
    return {
      'wifi_limit_mb': settings.wifiLimitMb,
      'mobile_limit_mb': settings.mobileLimitMb,
      'keep_days': settings.keepDays,
      'cache_limit_mb': settings.cacheLimitMb,
    };
  }
}
