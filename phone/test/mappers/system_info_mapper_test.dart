import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';
import 'package:api/api.dart' as api;

import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class _Mapper with SystemInfoApiMapper, SystemInfoJsonMapper {}

void main() {
  final mapper = _Mapper();

  api.SystemInfo apiInfo({String? minSupportedAppVersion}) {
    return api.SystemInfo(
      core: api.CoreInfo(version: Version(1, 0, 0)),
      postgres: api.PostgresInfo(version: '15.0'),
      minSupportedAppVersion: minSupportedAppVersion,
    );
  }

  WebtritSystemInfo domainInfo({Version? minSupportedAppVersion}) {
    return WebtritSystemInfo(
      core: CoreInfo(version: Version(1, 0, 0)),
      postgres: PostgresInfo(version: '15.0'),
      minSupportedAppVersion: minSupportedAppVersion,
    );
  }

  group('minSupportedAppVersion', () {
    test('api: parses a valid semver string into a Version', () {
      expect(
        mapper.systemInfoFromApi(apiInfo(minSupportedAppVersion: '1.5.0')).minSupportedAppVersion,
        Version(1, 5, 0),
      );
    });

    test('json: round-trips a version and null through to/from map', () {
      final map = mapper.systemInfoToMap(domainInfo(minSupportedAppVersion: Version(1, 5, 0)));
      expect(map['min_supported_app_version'], '1.5.0');
      expect(mapper.systemInfoFromMap(map).minSupportedAppVersion, Version(1, 5, 0));

      final empty = mapper.systemInfoToMap(domainInfo(minSupportedAppVersion: null));
      expect(empty['min_supported_app_version'], isNull);
      expect(mapper.systemInfoFromMap(empty).minSupportedAppVersion, isNull);
    });
  });

  // Conference video and the refusal of an update. A core that predates them
  // sends no key, and a cache written before the app read them has none.
  group('CoreInfo flags', () {
    final flags = <(String, bool Function(CoreInfo))>[
      ('conference_video', (core) => core.conferenceVideo),
      ('decline_update', (core) => core.declineUpdate),
    ];

    test('api: read from the JSON key of system-info; a core without the key has none', () {
      for (final (key, read) in flags) {
        final info = api.SystemInfo.fromJson({
          'core': {'version': '1.3.0', key: true},
          'postgres': {'version': '15.0'},
        });

        expect(read(mapper.systemInfoFromApi(info).core), isTrue, reason: key);
        expect(read(mapper.systemInfoFromApi(apiInfo()).core), isFalse, reason: key);
      }
    });

    test('json: round-trips it; a cache without the key reads as false', () {
      for (final (key, read) in flags) {
        final info = WebtritSystemInfo(
          core: CoreInfo(
            version: Version(1, 3, 0),
            conferenceVideo: key == 'conference_video',
            declineUpdate: key == 'decline_update',
          ),
          postgres: PostgresInfo(version: '15.0'),
        );

        final map = mapper.systemInfoToMap(info);
        expect(map['core'], containsPair(key, true), reason: key);
        expect(mapper.systemInfoFromMap(map).core, info.core, reason: key);

        final cached = mapper.systemInfoToMap(domainInfo());
        (cached['core'] as Map<String, dynamic>).remove(key);
        expect(read(mapper.systemInfoFromMap(cached).core), isFalse, reason: key);
      }
    });
  });

  // For how long the core reports a deleted notification. Absent from a core
  // that reports none - and from a cache written before the app read it, which
  // must not be taken for "zero days".
  group('CoreInfo notificationDeletedRetentionDays', () {
    api.SystemInfo fromCore(int? days) => api.SystemInfo(
      core: api.CoreInfo(version: Version(1, 0, 0), notificationDeletedRetentionDays: days),
      postgres: api.PostgresInfo(version: '15.0'),
    );

    test('comes from the API as the core sent it, survives the cache, and an old cache means none', () {
      expect(mapper.systemInfoFromApi(fromCore(180)).core.notificationDeletedRetentionDays, 180);
      expect(mapper.systemInfoFromApi(fromCore(null)).core.notificationDeletedRetentionDays, isNull);

      final map = mapper.systemInfoToMap(mapper.systemInfoFromApi(fromCore(180)));
      expect(mapper.systemInfoFromMap(map).core.notificationDeletedRetentionDays, 180);

      final cached = mapper.systemInfoToMap(domainInfo());
      (cached['core'] as Map<String, dynamic>).remove('notification_deleted_retention_days');
      expect(mapper.systemInfoFromMap(cached).core.notificationDeletedRetentionDays, isNull);
    });
  });

  // Whether and how the app sends its logs to the core. Absent from an older
  // core - and from a cache written before the app read it - which both mean
  // remote logging is off.
  group('CoreInfo mobileRemoteLogging', () {
    api.SystemInfo fromCore(api.MobileRemoteLoggingInfo? logging) => api.SystemInfo(
      core: api.CoreInfo(version: Version(1, 0, 0), mobileRemoteLogging: logging),
      postgres: api.PostgresInfo(version: '15.0'),
    );

    final expiresAt = DateTime.utc(2026, 11, 12);

    test('comes from the API with every field; an absent block maps to null', () {
      final info = mapper
          .systemInfoFromApi(
            fromCore(
              api.MobileRemoteLoggingInfo(
                available: true,
                enabled: true,
                level: 'FINE',
                anonymization: false,
                expiresAt: expiresAt,
                path: '/mobile-logs',
              ),
            ),
          )
          .core
          .mobileRemoteLogging;

      expect(
        info,
        MobileRemoteLoggingInfo(
          available: true,
          enabled: true,
          level: 'FINE',
          anonymization: false,
          expiresAt: expiresAt,
          path: '/mobile-logs',
        ),
      );
      expect(mapper.systemInfoFromApi(fromCore(null)).core.mobileRemoteLogging, isNull);
    });

    test('missing fields take the safe defaults: off, anonymized', () {
      final info = mapper.systemInfoFromApi(fromCore(const api.MobileRemoteLoggingInfo())).core.mobileRemoteLogging!;

      expect(info.available, isFalse);
      expect(info.enabled, isFalse);
      expect(info.anonymization, isTrue);
      expect(info.level, isNull);
      expect(info.expiresAt, isNull);
      expect(info.path, isNull);
    });

    test('survives the cache', () {
      final domain = mapper.systemInfoFromApi(
        fromCore(
          api.MobileRemoteLoggingInfo(
            available: true,
            enabled: true,
            level: 'INFO',
            anonymization: true,
            expiresAt: expiresAt,
            path: '/mobile-logs',
          ),
        ),
      );

      final restored = mapper.systemInfoFromJson(mapper.systemInfoToJson(domain));

      expect(restored.core.mobileRemoteLogging, domain.core.mobileRemoteLogging);
    });
  });
}
