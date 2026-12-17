import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/environment_config.dart';

void main() {
  group('EnvRegistry', () {
    late EnvRegistry registry;

    setUp(() => registry = EnvRegistry());

    test('string: override wins; empty and missing fall back to compile-time', () {
      registry.apply({'A': 'override'});
      expect(registry.string('A', 'default'), 'override');

      registry.apply({'A': ''});
      expect(registry.string('A', 'default'), 'default');

      registry.apply({});
      expect(registry.string('A', 'default'), 'default');
    });

    test('stringOrNull: empty and missing fall back (may be null)', () {
      registry.apply({'A': ''});
      expect(registry.stringOrNull('A', null), isNull);
      expect(registry.stringOrNull('A', 'd'), 'd');

      registry.apply({'A': 'x'});
      expect(registry.stringOrNull('A', 'd'), 'x');
    });

    test('boolean: true/false honoured; malformed and empty fall back', () {
      registry.apply({'B': 'TRUE'});
      expect(registry.boolean('B', false), isTrue);

      registry.apply({'B': 'false'});
      expect(registry.boolean('B', true), isFalse);

      registry.apply({'B': 'yes'}); // malformed -> compile-time
      expect(registry.boolean('B', true), isTrue);

      registry.apply({'B': ''}); // empty -> compile-time
      expect(registry.boolean('B', true), isTrue);

      registry.apply({});
      expect(registry.boolean('B', false), isFalse);
    });

    test('integer: numeric honoured; malformed and empty fall back', () {
      registry.apply({'N': '42'});
      expect(registry.integer('N', 1), 42);

      registry.apply({'N': 'abc'});
      expect(registry.integer('N', 7), 7);

      registry.apply({'N': ''});
      expect(registry.integer('N', 7), 7);
    });

    test('has / clear', () {
      registry.apply({'A': 'x'});
      expect(registry.has('A'), isTrue);

      registry.clear();
      expect(registry.has('A'), isFalse);
    });
  });

  group('EnvironmentConfig overrides', () {
    tearDown(EnvironmentConfig.clearOverrides);

    test('a non-positive polling-interval override falls back to the default', () {
      const name = EnvironmentConfig.USER_REPOSITORY_POLLING_INTERVAL_SECONDS__NAME;

      EnvironmentConfig.applyOverrides({name: '0'});
      expect(EnvironmentConfig.USER_REPOSITORY_POLLING_INTERVAL_SECONDS, 900);

      EnvironmentConfig.applyOverrides({name: '-5'});
      expect(EnvironmentConfig.USER_REPOSITORY_POLLING_INTERVAL_SECONDS, 900);

      EnvironmentConfig.applyOverrides({name: '30'});
      expect(EnvironmentConfig.USER_REPOSITORY_POLLING_INTERVAL_SECONDS, 30);
    });

    group('call history walk', () {
      test('the slice widths are configurable in days and reject a non-positive value', () {
        const firstName = EnvironmentConfig.CDRS_HISTORY_FIRST_WINDOW_DAYS__NAME;
        const maxName = EnvironmentConfig.CDRS_HISTORY_MAX_WINDOW_DAYS__NAME;

        EnvironmentConfig.applyOverrides({firstName: '2', maxName: '30'});
        expect(EnvironmentConfig.CDRS_HISTORY_FIRST_WINDOW_DAYS, 2);
        expect(EnvironmentConfig.CDRS_HISTORY_MAX_WINDOW_DAYS, 30);

        // A day is the smallest unit on offer, so zero is not a narrower slice
        // - it is a misconfiguration, and the default stands.
        EnvironmentConfig.applyOverrides({firstName: '0', maxName: '-1'});
        expect(EnvironmentConfig.CDRS_HISTORY_FIRST_WINDOW_DAYS, 7);
        expect(EnvironmentConfig.CDRS_HISTORY_MAX_WINDOW_DAYS, 90);
      });

      test('the horizon takes zero, because zero is how the walk is switched off', () {
        const name = EnvironmentConfig.CDRS_HISTORY_HORIZON_DAYS__NAME;

        EnvironmentConfig.applyOverrides({name: '30'});
        expect(EnvironmentConfig.CDRS_HISTORY_HORIZON_DAYS, 30);

        EnvironmentConfig.applyOverrides({name: '0'});
        expect(EnvironmentConfig.CDRS_HISTORY_HORIZON_DAYS, 0);

        EnvironmentConfig.applyOverrides({name: '-5'});
        expect(EnvironmentConfig.CDRS_HISTORY_HORIZON_DAYS, 365);
      });
    });

    group('external contacts polling interval by presence mode', () {
      const offName = EnvironmentConfig.EXTERNAL_CONTACTS_REPOSITORY_POLLING_INTERVAL_SECONDS__NAME;
      const onName = EnvironmentConfig.EXTERNAL_CONTACTS_HYBRID_PRESENCE_POLLING_INTERVAL_SECONDS__NAME;
      // Run this group with --dart-define=<name>=0 and =-1 as well: a non-positive
      // build value must clamp to the code default, never reach the scheduler as
      // a zero delay.
      const offConfigured = int.fromEnvironment(offName, defaultValue: 300);
      const onConfigured = int.fromEnvironment(onName, defaultValue: 1800);
      final offFallback = offConfigured > 0 ? offConfigured : 300;
      final onFallback = onConfigured > 0 ? onConfigured : 1800;

      test('a non-positive build value clamps to the positive code default', () {
        // Under a plain run both are the defaults; under --dart-define=...=0 or
        // -1 the getters must still be positive and equal the fallback.
        expect(EnvironmentConfig.EXTERNAL_CONTACTS_REPOSITORY_POLLING_INTERVAL_SECONDS, offFallback);
        expect(EnvironmentConfig.EXTERNAL_CONTACTS_REPOSITORY_POLLING_INTERVAL_SECONDS, greaterThan(0));
        expect(EnvironmentConfig.EXTERNAL_CONTACTS_HYBRID_PRESENCE_POLLING_INTERVAL_SECONDS, onFallback);
        expect(EnvironmentConfig.EXTERNAL_CONTACTS_HYBRID_PRESENCE_POLLING_INTERVAL_SECONDS, greaterThan(0));
      });

      test('the selector picks the interval for the presence mode', () {
        expect(EnvironmentConfig.externalContactsPollingSeconds(hybridPresence: false), offFallback);
        expect(EnvironmentConfig.externalContactsPollingSeconds(hybridPresence: true), onFallback);

        EnvironmentConfig.applyOverrides({offName: '90', onName: '2400'});
        expect(EnvironmentConfig.externalContactsPollingSeconds(hybridPresence: false), 90);
        expect(EnvironmentConfig.externalContactsPollingSeconds(hybridPresence: true), 2400);
      });
    });

    group('polling jitter percent', () {
      const name = EnvironmentConfig.POLLING_JITTER_PERCENT__NAME;
      const configured = int.fromEnvironment('WEBTRIT_APP_POLLING_JITTER_PERCENT', defaultValue: 10);
      final fallback = configured >= 0 && configured <= 100 ? configured : 10;

      test('runtime values include zero to disable jitter', () {
        for (final percent in [0, 5, 100]) {
          EnvironmentConfig.applyOverrides({name: '$percent'});
          expect(EnvironmentConfig.POLLING_JITTER_PERCENT, percent);
        }
      });

      for (final invalid in ['', 'abc', '1.5', '-1', '101']) {
        test('invalid runtime value "$invalid" uses the validated build value', () {
          EnvironmentConfig.applyOverrides({name: invalid});
          expect(EnvironmentConfig.POLLING_JITTER_PERCENT, fallback);
        });
      }
    });

    group('leading refresh min-age cap', () {
      const name = EnvironmentConfig.POLLING_LEADING_REFRESH_MIN_AGE_CAP_SECONDS__NAME;
      const configured = int.fromEnvironment(
        'WEBTRIT_APP_POLLING_LEADING_REFRESH_MIN_AGE_CAP_SECONDS',
        defaultValue: 30,
      );
      const fallback = configured >= 0 ? configured : 30;

      test('runtime values include zero to disable the gate', () {
        for (final seconds in [0, 5, 60]) {
          EnvironmentConfig.applyOverrides({name: '$seconds'});
          expect(EnvironmentConfig.POLLING_LEADING_REFRESH_MIN_AGE_CAP_SECONDS, seconds);
        }
        EnvironmentConfig.clearOverrides();
        expect(EnvironmentConfig.POLLING_LEADING_REFRESH_MIN_AGE_CAP_SECONDS, fallback);
      });

      for (final invalid in ['', 'abc', '1.5', '-5']) {
        test('invalid runtime value "$invalid" uses the validated build value', () {
          EnvironmentConfig.applyOverrides({name: invalid});
          expect(EnvironmentConfig.POLLING_LEADING_REFRESH_MIN_AGE_CAP_SECONDS, fallback);
        });
      }
    });

    test('domain settings are trimmed; whitespace alone means off', () {
      // APP_LINK_DOMAIN must match the host the build put in the manifest; whitespace only leaves deep links off,
      // matching a build that declares no filter. IOS_SCREEN_SHARE_APP_GROUP: whitespace alone means no extension.
      for (final (name, read, value) in [
        (EnvironmentConfig.APP_LINK_DOMAIN__NAME, () => EnvironmentConfig.APP_LINK_DOMAIN, 'app.example.com'),
        (
          EnvironmentConfig.IOS_SCREEN_SHARE_APP_GROUP__NAME,
          () => EnvironmentConfig.IOS_SCREEN_SHARE_APP_GROUP,
          'group.com.example.app',
        ),
      ]) {
        EnvironmentConfig.applyOverrides({name: '  $value  '});
        expect(read(), value, reason: name);

        EnvironmentConfig.applyOverrides({name: '   '});
        expect(read(), isEmpty, reason: name);
      }

      // No define in a test run, so the build value is empty: the share is off.
      EnvironmentConfig.clearOverrides();
      expect(EnvironmentConfig.IOS_SCREEN_SHARE_APP_GROUP, isEmpty);
    });
  });
}
