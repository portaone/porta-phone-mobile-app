import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:mocktail/mocktail.dart';

import 'package:theme_schema/models/models.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

import '../mocks/mocks.dart';

void main() {
  test('LoggingMapper.map: an override wins over SupportedLoggingConfig, an unknown or absent level is INFO', () {
    for (final (supported, overrides, expected, why) in <(List<SupportedFeature>, FeatureOverrides, Level, String)>[
      (
        [const SupportedFeature.loggingConfig(logLevel: 'WARNING')],
        FeatureOverrides(logLevel: Level.FINE),
        Level.FINE,
        'override takes priority over SupportedLoggingConfig',
      ),
      (
        [const SupportedFeature.loggingConfig(logLevel: 'WARNING')],
        const FeatureOverrides(),
        Level.WARNING,
        'SupportedLoggingConfig is used when no override',
      ),
      ([], const FeatureOverrides(), Level.INFO, 'no override and no SupportedLoggingConfig'),
      (
        [const SupportedFeature.loggingConfig(logLevel: 'UNKNOWN_LEVEL')],
        const FeatureOverrides(),
        Level.INFO,
        'SupportedLoggingConfig has an unknown logLevel string',
      ),
    ]) {
      final appConfig = MockAppConfig();
      when(() => appConfig.supported).thenReturn(supported);

      expect(LoggingMapper.map(appConfig, overrides).logLevel, expected, reason: why);
    }
  });

  test('LoggingMapper.mapFromOverridesOnly uses the override level, INFO without one', () {
    expect(LoggingMapper.mapFromOverridesOnly(FeatureOverrides(logLevel: Level.FINE)).logLevel, Level.FINE);
    expect(LoggingMapper.mapFromOverridesOnly(const FeatureOverrides()).logLevel, Level.INFO);
  });
}
