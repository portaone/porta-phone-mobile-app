import 'package:logging/logging.dart';

import 'package:webtrit_phone/data/app_preferences.dart';
import 'package:webtrit_phone/mappers/json/attachments_settings_mapper.dart';
import 'package:webtrit_phone/models/attachments_settings.dart';

final _logger = Logger('AttachmentsSettingsRepository');

/// What this device chose about the files of received messages: fetching
/// ahead and the cache's thresholds ([AttachmentsSettings]).
abstract interface class AttachmentsSettingsRepository {
  /// This device's choice, or the defaults where it has made none.
  AttachmentsSettings getAttachmentsSettings();

  Future<void> setAttachmentsSettings(AttachmentsSettings settings);

  Future<void> clear();
}

class AttachmentsSettingsRepositoryPrefsImpl
    with AttachmentsSettingsJsonMapper
    implements AttachmentsSettingsRepository {
  AttachmentsSettingsRepositoryPrefsImpl(this._appPreferences);

  final AppPreferences _appPreferences;
  final _prefsKey = 'attachments-settings';

  @override
  AttachmentsSettings getAttachmentsSettings() {
    final json = _appPreferences.getString(_prefsKey);
    if (json == null) return const AttachmentsSettings();
    try {
      return attachmentsSettingsFromJson(json);
    } catch (e) {
      // A value that no longer reads must not stop the files of messages.
      _logger.warning('Stored attachments settings were not read: $e');
      return const AttachmentsSettings();
    }
  }

  @override
  Future<void> setAttachmentsSettings(AttachmentsSettings settings) {
    return _appPreferences.setString(_prefsKey, attachmentsSettingsToJson(settings));
  }

  @override
  Future<void> clear() => _appPreferences.remove(_prefsKey);
}
