import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../mocks/mock_app_preferences.dart';

void main() {
  late MockAppPreferences prefs;
  late AttachmentsSettingsRepository repository;

  setUp(() {
    prefs = MockAppPreferences();
    repository = AttachmentsSettingsRepositoryPrefsImpl(prefs);
  });

  test('a device that chose nothing has the built-in defaults', () {
    expect(
      repository.getAttachmentsSettings(),
      const AttachmentsSettings(wifiLimitMb: 25, mobileLimitMb: 5, keepDays: 30, cacheLimitMb: 2048),
    );
  });

  test('a choice is kept, and cleared at sign-out back to the defaults', () async {
    const chosen = AttachmentsSettings(wifiLimitMb: 0, mobileLimitMb: 1, keepDays: 365, cacheLimitMb: 0);
    await repository.setAttachmentsSettings(chosen);
    expect(repository.getAttachmentsSettings(), chosen);

    await repository.clear();
    expect(repository.getAttachmentsSettings(), const AttachmentsSettings());
  });

  test('a stored value that does not read takes the defaults, field by field', () async {
    await prefs.setString('attachments-settings', '{"wifi_limit_mb": 50, "keep_days": -1, "cache_limit_mb": "x"}');
    expect(repository.getAttachmentsSettings(), const AttachmentsSettings(wifiLimitMb: 50));

    await prefs.setString('attachments-settings', 'not json');
    expect(repository.getAttachmentsSettings(), const AttachmentsSettings());
  });

  test('the limit of a download goes by the network, in bytes; 0 is off and no limit', () {
    const settings = AttachmentsSettings(wifiLimitMb: 25, mobileLimitMb: 0, cacheLimitMb: 0);
    expect(settings.downloadLimitBytes(unmetered: true), 25 * 1024 * 1024);
    expect(settings.downloadLimitBytes(unmetered: false), 0);
    expect(settings.cacheLimitBytes, isNull);
    expect(const AttachmentsSettings().cacheLimitBytes, 2048 * 1024 * 1024);
  });
}
