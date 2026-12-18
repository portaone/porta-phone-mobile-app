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

  // Whether a toll-free number of the user may send an SMS or a group message.
  // A core that predates the flags sends no key, and that allows: the core
  // still refuses on send.
  group('CoreInfo toll-free senders', () {
    api.SystemInfo fromJson(Map<String, Object?> messaging) => api.SystemInfo.fromJson({
      'core': {'version': '1.3.0', 'messaging': messaging},
      'postgres': {'version': '15.0'},
    });

    test('api: read from sms and group_mms of core.messaging', () {
      final core = mapper
          .systemInfoFromApi(
            fromJson({
              'sms': {'toll_free_senders': false},
              'group_mms': {'available': true, 'max_recipients': 9, 'toll_free_senders': false},
            }),
          )
          .core;

      expect(core.messaging.sms, const SmsInfo(tollFreeSenders: false));
      expect(core.messaging.groupMms, const GroupMmsInfo(available: true, maxRecipients: 9, tollFreeSenders: false));
    });

    test('api: a core without the keys allows toll-free numbers', () {
      final core = mapper
          .systemInfoFromApi(
            fromJson({
              'sms': <String, Object?>{},
              'group_mms': {'available': true, 'max_recipients': 9},
            }),
          )
          .core;

      expect(core.messaging.sms.tollFreeSenders, isTrue);
      expect(core.messaging.groupMms.tollFreeSenders, isTrue);
      expect(mapper.systemInfoFromApi(apiInfo()).core.messaging.sms, SmsInfo.none);
      expect(SmsInfo.none.tollFreeSenders, isTrue);
    });

    test('api: an sms block that cannot be read is as if the core sent none', () {
      final core = mapper
          .systemInfoFromApi(
            fromJson({
              'sms': {'toll_free_senders': 'no'},
            }),
          )
          .core;

      expect(core.messaging.sms, SmsInfo.none);
    });

    test('api: a group_mms flag that is not a bool allows, and leaves groups on', () {
      for (final malformed in <Object>['false', 0, <String, Object?>{}]) {
        final core = mapper
            .systemInfoFromApi(
              fromJson({
                'group_mms': {'available': true, 'max_recipients': 9, 'toll_free_senders': malformed},
              }),
            )
            .core;

        expect(core.messaging.groupMms, const GroupMmsInfo(available: true, maxRecipients: 9, tollFreeSenders: true));
      }
    });

    test('api: the rest of the group_mms block is read as strictly as before', () {
      final core = mapper
          .systemInfoFromApi(
            fromJson({
              'group_mms': {'available': 'yes', 'max_recipients': 9, 'toll_free_senders': false},
            }),
          )
          .core;

      expect(core.messaging.groupMms, GroupMmsInfo.none);
    });

    test('json: round-trips both flags', () {
      final info = WebtritSystemInfo(
        core: CoreInfo(
          version: Version(1, 3, 0),
          messaging: const MessagingInfo(
            sms: SmsInfo(tollFreeSenders: false),
            groupMms: GroupMmsInfo(available: true, maxRecipients: 9, tollFreeSenders: false),
          ),
        ),
        postgres: PostgresInfo(version: '15.0'),
      );

      final map = mapper.systemInfoToMap(info);
      expect((map['core'] as Map)['messaging'], containsPair('sms', {'toll_free_senders': false, 'attachments': null}));
      expect(mapper.systemInfoFromMap(map).core, info.core);
    });

    test('json: a cache without the keys allows toll-free numbers', () {
      final map = mapper.systemInfoToMap(
        WebtritSystemInfo(
          core: CoreInfo(
            version: Version(1, 3, 0),
            messaging: const MessagingInfo(groupMms: GroupMmsInfo(available: true, maxRecipients: 9)),
          ),
          postgres: PostgresInfo(version: '15.0'),
        ),
      );
      final messaging = (map['core'] as Map<String, dynamic>)['messaging'] as Map<String, dynamic>;
      messaging.remove('sms');
      (messaging['group_mms'] as Map<String, dynamic>).remove('toll_free_senders');

      final read = mapper.systemInfoFromMap(map).core.messaging;
      expect(read.sms, SmsInfo.none);
      expect(read.groupMms.tollFreeSenders, isTrue);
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

  group('CoreInfo chat attachments', () {
    api.SystemInfo fromJson(Object? attachments) => api.SystemInfo.fromJson({
      'core': {
        'version': '1.5.2',
        'messaging': {
          'chat': {'attachments': attachments},
        },
      },
      'postgres': {'version': '15.0'},
    });

    const sent = {
      'kinds': ['image', 'video', 'hologram'],
      'max_count': 10,
      'max_file_size': 209715200,
      'max_message_size': null,
      'max_video_duration_ms': 600000,
      'max_audio_duration_ms': 1200000,
      'encoding': {
        'image': {'max_side': 2048, 'quality': 80},
        'video': {'max_side': 1280, 'video_bitrate': 2000000, 'audio_bitrate': 128000},
      },
    };

    test('api: read from core.messaging.chat.attachments, a kind this build does not know kept', () {
      final attachments = mapper.systemInfoFromApi(fromJson(sent)).core.messaging.chat.attachments!;

      expect(attachments.kinds, ['image', 'video', 'hologram']);
      expect(attachments.allows(AttachmentKind.image), isTrue);
      expect(attachments.allows(AttachmentKind.voice), isFalse);
      expect(attachments.maxCount, 10);
      expect(attachments.maxFileSize, 209715200);
      expect(attachments.maxMessageSize, isNull);
      expect(attachments.imageEncoding, const ImageEncoding(maxSide: 2048, quality: 80));
    });

    test('api: no file store, or a core without the block, means no attachments in chats', () {
      expect(mapper.systemInfoFromApi(fromJson(null)).core.messaging.chat.attachments, isNull);
      expect(mapper.systemInfoFromApi(apiInfo()).core.messaging.chat, ChatMessagingInfo.none);
    });

    test('api: an encoding the core sends out of any sane bounds is brought within them', () {
      final wild = {
        ...sent,
        'encoding': {
          'image': {'max_side': 16, 'quality': 1000},
        },
      };

      final encoding = mapper.systemInfoFromApi(fromJson(wild)).core.messaging.chat.attachments!.imageEncoding!;

      expect(encoding.maxSide, 320);
      expect(encoding.quality, 100);
    });

    test('json: the stored copy round-trips', () {
      final info = mapper.systemInfoFromApi(fromJson(sent));

      final read = mapper.systemInfoFromMap(mapper.systemInfoToMap(info));

      expect(read.core.messaging.chat, info.core.messaging.chat);
      final without = mapper.systemInfoFromApi(fromJson(null));
      expect(mapper.systemInfoFromMap(mapper.systemInfoToMap(without)).core.messaging.chat.attachments, isNull);
    });
  });

  // What an SMS and a group message may carry: the shape of a chat's, with the
  // size of the whole message as the limit and no encoding.
  group('CoreInfo SMS and group attachments', () {
    api.SystemInfo fromJson(Object? sms, Object? groupMms) => api.SystemInfo.fromJson({
      'core': {
        'version': '1.5.2',
        'messaging': {
          'sms': {'toll_free_senders': true, 'attachments': sms},
          'group_mms': {'available': true, 'max_recipients': 9, 'attachments': groupMms},
        },
      },
      'postgres': {'version': '15.0'},
    });

    const mms = {
      'kinds': ['image', 'video', 'audio', 'contact'],
      'max_count': 10,
      'max_file_size': null,
      'max_message_size': 512000,
      'max_video_duration_ms': 60000,
      'max_audio_duration_ms': null,
      'encoding': null,
    };

    test('api: read from sms and group_mms of core.messaging, with no encoding of their own', () {
      final messaging = mapper.systemInfoFromApi(fromJson(mms, mms)).core.messaging;

      final sms = messaging.sms.attachments!;
      expect(sms.maxMessageSize, 512000);
      expect(sms.maxFileSize, isNull);
      expect(sms.maxCount, 10);
      expect(sms.maxAudioDurationMs, isNull);
      expect((sms.imageEncoding, sms.videoEncoding), (null, null));
      expect(messaging.groupMms.attachments, sms);
      // The rest of each block is read as before.
      expect(messaging.groupMms.canStartGroups, isTrue);
    });

    test('the size of a message from a toll-free number is read beside the ordinary one and kept in the copy', () {
      final info = mapper.systemInfoFromApi(fromJson({...mms, 'toll_free_max_message_size': 498750}, mms));

      expect(info.core.messaging.sms.attachments!.tollFreeMaxMessageSize, 498750);
      // A core that does not say has one size for every sender.
      expect(info.core.messaging.groupMms.attachments!.tollFreeMaxMessageSize, isNull);
      final read = mapper.systemInfoFromMap(mapper.systemInfoToMap(info)).core.messaging;
      expect(read.sms.attachments!.tollFreeMaxMessageSize, 498750);
    });

    test('api: a provider that sends no MMS means no attachments in SMS and groups', () {
      final messaging = mapper.systemInfoFromApi(fromJson(null, null)).core.messaging;

      expect(messaging.sms.attachments, isNull);
      expect(messaging.groupMms.attachments, isNull);
      expect(mapper.systemInfoFromApi(apiInfo()).core.messaging.sms.attachments, isNull);
    });

    test('json: the stored copy round-trips, with and without', () {
      final info = mapper.systemInfoFromApi(fromJson(mms, null));

      final read = mapper.systemInfoFromMap(mapper.systemInfoToMap(info)).core.messaging;

      expect(read.sms, info.core.messaging.sms);
      expect(read.groupMms, info.core.messaging.groupMms);
      expect(read.groupMms.attachments, isNull);
    });
  });
}
