import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/mappers/json/audio_processing_settings_mapper.dart';
import 'package:webtrit_phone/models/audio_processing_settings.dart';

class _Mapper with AudioProcessingSettingsJsonMapper {}

void main() {
  final mapper = _Mapper();

  group('voice noise reduction', () {
    test('is kept through a save and a load, and is off for settings saved before it existed', () {
      const settings = AudioProcessingSettings(noiseSuppression: false, voiceNoiseReduction: true);

      final loaded = mapper.audioProcessingSettingsFromJson(mapper.audioProcessingSettingsToJson(settings));

      expect(loaded.voiceNoiseReduction, isTrue);
      expect(loaded, settings);

      final legacy = mapper.audioProcessingSettingsFromJson('{"noiseSuppression":true}');

      expect(legacy.voiceNoiseReduction, isNull);
      expect(legacy.noiseSuppression, isTrue);
    });
  });
}
