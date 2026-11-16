import 'package:flutter_test/flutter_test.dart';

import 'package:pub_semver/pub_semver.dart';
import 'package:api/api.dart' as api;

import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

class _Mapper with SystemInfoApiMapper, SystemInfoJsonMapper {}

void main() {
  final mapper = _Mapper();

  api.SystemInfo apiInfo({String? minSupportedAppVersion, String? bundleVersion}) {
    return api.SystemInfo(
      core: api.CoreInfo(version: Version(1, 0, 0)),
      postgres: api.PostgresInfo(version: '15.0'),
      minSupportedAppVersion: minSupportedAppVersion,
      bundleVersion: bundleVersion,
    );
  }

  WebtritSystemInfo domainInfo({Version? minSupportedAppVersion, String? bundleVersion}) {
    return WebtritSystemInfo(
      core: CoreInfo(version: Version(1, 0, 0)),
      postgres: PostgresInfo(version: '15.0'),
      minSupportedAppVersion: minSupportedAppVersion,
      bundleVersion: bundleVersion,
    );
  }

  group('SystemInfoApiMapper.systemInfoFromApi minSupportedAppVersion', () {
    test('parses a valid semver string into a Version', () {
      expect(
        mapper.systemInfoFromApi(apiInfo(minSupportedAppVersion: '1.5.0')).minSupportedAppVersion,
        Version(1, 5, 0),
      );
    });

    test('maps null to null', () {
      expect(mapper.systemInfoFromApi(apiInfo(minSupportedAppVersion: null)).minSupportedAppVersion, isNull);
    });

    test('maps a malformed string to null instead of throwing', () {
      expect(mapper.systemInfoFromApi(apiInfo(minSupportedAppVersion: '1.x')).minSupportedAppVersion, isNull);
    });
  });

  group('SystemInfoJsonMapper minSupportedAppVersion round-trip', () {
    test('round-trips a non-null version through to/from map', () {
      final map = mapper.systemInfoToMap(domainInfo(minSupportedAppVersion: Version(1, 5, 0)));
      expect(map['min_supported_app_version'], '1.5.0');
      expect(mapper.systemInfoFromMap(map).minSupportedAppVersion, Version(1, 5, 0));
    });

    test('round-trips null', () {
      final map = mapper.systemInfoToMap(domainInfo(minSupportedAppVersion: null));
      expect(map['min_supported_app_version'], isNull);
      expect(mapper.systemInfoFromMap(map).minSupportedAppVersion, isNull);
    });

    test('reads a malformed cached value as null instead of throwing', () {
      final map = mapper.systemInfoToMap(domainInfo())..['min_supported_app_version'] = 'garbage';
      expect(mapper.systemInfoFromMap(map).minSupportedAppVersion, isNull);
    });
  });

  group('SystemInfoApiMapper.systemInfoFromApi bundleVersion', () {
    test('passes the raw string through', () {
      expect(mapper.systemInfoFromApi(apiInfo(bundleVersion: '0.14.7')).bundleVersion, '0.14.7');
    });

    test('maps null to null', () {
      expect(mapper.systemInfoFromApi(apiInfo(bundleVersion: null)).bundleVersion, isNull);
    });
  });

  group('SystemInfoJsonMapper bundleVersion round-trip', () {
    test('round-trips a non-null value through to/from map', () {
      final map = mapper.systemInfoToMap(domainInfo(bundleVersion: '0.14.7'));
      expect(map['bundle_version'], '0.14.7');
      expect(mapper.systemInfoFromMap(map).bundleVersion, '0.14.7');
    });

    test('round-trips null', () {
      final map = mapper.systemInfoToMap(domainInfo(bundleVersion: null));
      expect(map['bundle_version'], isNull);
      expect(mapper.systemInfoFromMap(map).bundleVersion, isNull);
    });

    test('reads a cached map without the key as null', () {
      final map = mapper.systemInfoToMap(domainInfo())..remove('bundle_version');
      expect(mapper.systemInfoFromMap(map).bundleVersion, isNull);
    });
  });

  // Conference video. A core that predates it sends no key, and a cache written
  // before the app read it has none.
  group('CoreInfo conferenceVideo', () {
    test('api: read from the JSON key of system-info', () {
      final info = api.SystemInfo.fromJson({
        'core': {'version': '1.3.0', 'conference_video': true},
        'postgres': {'version': '15.0'},
      });

      expect(mapper.systemInfoFromApi(info).core.conferenceVideo, isTrue);
    });

    test('api: a core without the key has none', () {
      expect(mapper.systemInfoFromApi(apiInfo()).core.conferenceVideo, isFalse);
    });

    test('json: round-trips it', () {
      final info = WebtritSystemInfo(
        core: CoreInfo(version: Version(1, 3, 0), conferenceVideo: true),
        postgres: PostgresInfo(version: '15.0'),
      );

      final map = mapper.systemInfoToMap(info);
      expect(map['core'], containsPair('conference_video', true));
      expect(mapper.systemInfoFromMap(map).core, info.core);
    });

    test('json: a cache without the key reads as false', () {
      final map = mapper.systemInfoToMap(domainInfo());
      (map['core'] as Map<String, dynamic>).remove('conference_video');

      expect(mapper.systemInfoFromMap(map).core.conferenceVideo, isFalse);
    });
  });

  // The refusal of an update. A core that predates the request sends no key.
  group('CoreInfo declineUpdate', () {
    test('api: read from the JSON key of system-info', () {
      final info = api.SystemInfo.fromJson({
        'core': {'version': '1.3.0', 'decline_update': true},
        'postgres': {'version': '15.0'},
      });

      expect(mapper.systemInfoFromApi(info).core.declineUpdate, isTrue);
    });

    test('api: a core without the key has none', () {
      expect(mapper.systemInfoFromApi(apiInfo()).core.declineUpdate, isFalse);
    });

    test('json: round-trips it', () {
      final info = WebtritSystemInfo(
        core: CoreInfo(version: Version(1, 3, 0), declineUpdate: true),
        postgres: PostgresInfo(version: '15.0'),
      );

      final map = mapper.systemInfoToMap(info);
      expect(map['core'], containsPair('decline_update', true));
      expect(mapper.systemInfoFromMap(map).core, info.core);
    });

    test('json: a cache without the key reads as false', () {
      final map = mapper.systemInfoToMap(domainInfo());
      (map['core'] as Map<String, dynamic>).remove('decline_update');

      expect(mapper.systemInfoFromMap(map).core.declineUpdate, isFalse);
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

    test('comes from the API as the core sent it, absent included', () {
      expect(mapper.systemInfoFromApi(fromCore(180)).core.notificationDeletedRetentionDays, 180);
      expect(mapper.systemInfoFromApi(fromCore(null)).core.notificationDeletedRetentionDays, isNull);
    });

    test('survives the cache', () {
      final map = mapper.systemInfoToMap(mapper.systemInfoFromApi(fromCore(180)));
      expect(mapper.systemInfoFromMap(map).core.notificationDeletedRetentionDays, 180);
    });

    test('a cache written before the app read it means the core reports none', () {
      final map = mapper.systemInfoToMap(domainInfo());
      (map['core'] as Map<String, dynamic>).remove('notification_deleted_retention_days');
      expect(mapper.systemInfoFromMap(map).core.notificationDeletedRetentionDays, isNull);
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

    test('comes from the API with every field', () {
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
    });

    test('an absent block maps to null', () {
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

    test('a cache written before the app read it has none', () {
      final map = mapper.systemInfoToMap(domainInfo());
      (map['core'] as Map<String, dynamic>).remove('mobile_remote_logging');
      expect(mapper.systemInfoFromMap(map).core.mobileRemoteLogging, isNull);
    });
  });
}
