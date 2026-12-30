import 'dart:convert';

import 'package:pub_semver/pub_semver.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/version_utils.dart';

mixin SystemInfoJsonMapper {
  WebtritSystemInfo systemInfoFromJson(String json) {
    return systemInfoFromMap(jsonDecode(json));
  }

  String systemInfoToJson(WebtritSystemInfo data) {
    return jsonEncode(systemInfoToMap(data));
  }

  WebtritSystemInfo systemInfoFromMap(Map<String, dynamic> map) {
    return WebtritSystemInfo(
      core: coreInfoFromMap(map['core']),
      postgres: postgresInfoFromMap(map['postgres']),
      adapter: map['adapter'] != null ? adapterInfoFromMap(map['adapter']) : null,
      janus: map['janus'] != null ? janusInfoFromMap(map['janus']) : null,
      gorush: map['gorush'] != null ? gorushInfoFromMap(map['gorush']) : null,
      minSupportedAppVersion: tryParseVersion(map['min_supported_app_version']),
      bundleVersion: map['bundle_version'],
    );
  }

  Map<String, dynamic> systemInfoToMap(WebtritSystemInfo systemInfo) {
    return {
      'core': coreInfoToMap(systemInfo.core),
      'postgres': postgresInfoToMap(systemInfo.postgres),
      'adapter': systemInfo.adapter != null ? adapterInfoToMap(systemInfo.adapter!) : null,
      'janus': systemInfo.janus != null ? janusInfoToMap(systemInfo.janus!) : null,
      'gorush': systemInfo.gorush != null ? gorushInfoToMap(systemInfo.gorush!) : null,
      'min_supported_app_version': systemInfo.minSupportedAppVersion?.toString(),
      'bundle_version': systemInfo.bundleVersion,
    };
  }

  CoreInfo coreInfoFromMap(Map<String, dynamic> map) {
    return CoreInfo(
      version: Version.parse(map['version']),
      iceServersConfigured: map['ice_servers_configured'] == true,
      notificationDeletedRetentionDays: map['notification_deleted_retention_days'] as int?,
      mobileRemoteLogging: map['mobile_remote_logging'] != null
          ? mobileRemoteLoggingInfoFromMap(map['mobile_remote_logging'])
          : null,
      conferenceVideo: map['conference_video'] == true,
      declineUpdate: map['decline_update'] == true,
      messaging: map['messaging'] is Map<String, dynamic> ? messagingInfoFromMap(map['messaging']) : MessagingInfo.none,
    );
  }

  MessagingInfo messagingInfoFromMap(Map<String, dynamic> map) {
    final chat = map['chat'];
    return MessagingInfo(
      chat: ChatMessagingInfo(
        attachments: chat is Map<String, dynamic> && chat['attachments'] is Map<String, dynamic>
            ? attachmentsInfoFromMap(chat['attachments'])
            : null,
      ),
      sms: map['sms'] is Map<String, dynamic> ? smsInfoFromMap(map['sms']) : SmsInfo.none,
      groupMms: map['group_mms'] is Map<String, dynamic> ? groupMmsInfoFromMap(map['group_mms']) : GroupMmsInfo.none,
    );
  }

  Map<String, dynamic> messagingInfoToMap(MessagingInfo info) {
    final attachments = info.chat.attachments;
    return {
      'chat': {'attachments': attachments != null ? attachmentsInfoToMap(attachments) : null},
      'sms': smsInfoToMap(info.sms),
      'group_mms': groupMmsInfoToMap(info.groupMms),
    };
  }

  AttachmentsInfo attachmentsInfoFromMap(Map<String, dynamic> map) {
    int? number(String key) => map[key] is int ? map[key] as int : null;
    final kinds = map['kinds'];
    final image = map['image_encoding'];
    final video = map['video_encoding'];
    return AttachmentsInfo(
      kinds: kinds is List ? kinds.whereType<String>().toList() : const [],
      maxCount: number('max_count'),
      maxFileSize: number('max_file_size'),
      maxMessageSize: number('max_message_size'),
      tollFreeMaxMessageSize: number('toll_free_max_message_size'),
      maxVideoDurationMs: number('max_video_duration_ms'),
      maxAudioDurationMs: number('max_audio_duration_ms'),
      imageEncoding: image is Map<String, dynamic>
          ? ImageEncoding.bounded(
              maxSide: image['max_side'] is int ? image['max_side'] as int : null,
              quality: image['quality'] is int ? image['quality'] as int : null,
            )
          : null,
      videoEncoding: video is Map<String, dynamic>
          ? VideoEncoding.bounded(
              maxSide: video['max_side'] is int ? video['max_side'] as int : null,
              videoBitrate: video['video_bitrate'] is int ? video['video_bitrate'] as int : null,
              audioBitrate: video['audio_bitrate'] is int ? video['audio_bitrate'] as int : null,
            )
          : null,
    );
  }

  Map<String, dynamic> attachmentsInfoToMap(AttachmentsInfo info) {
    final image = info.imageEncoding;
    final video = info.videoEncoding;
    return {
      'kinds': info.kinds,
      'max_count': info.maxCount,
      'max_file_size': info.maxFileSize,
      'max_message_size': info.maxMessageSize,
      'toll_free_max_message_size': info.tollFreeMaxMessageSize,
      'max_video_duration_ms': info.maxVideoDurationMs,
      'max_audio_duration_ms': info.maxAudioDurationMs,
      'image_encoding': image != null ? {'max_side': image.maxSide, 'quality': image.quality} : null,
      'video_encoding': video != null
          ? {'max_side': video.maxSide, 'video_bitrate': video.videoBitrate, 'audio_bitrate': video.audioBitrate}
          : null,
    };
  }

  GroupMmsInfo groupMmsInfoFromMap(Map<String, dynamic> map) {
    final maxRecipients = map['max_recipients'];
    return GroupMmsInfo(
      available: map['available'] == true,
      maxRecipients: maxRecipients is int ? maxRecipients : null,
      // Only an explicit false restricts: a copy stored before the flag existed allows.
      tollFreeSenders: map['toll_free_senders'] != false,
      attachments: map['attachments'] is Map<String, dynamic> ? attachmentsInfoFromMap(map['attachments']) : null,
    );
  }

  Map<String, dynamic> groupMmsInfoToMap(GroupMmsInfo info) {
    final attachments = info.attachments;
    return {
      'available': info.available,
      'max_recipients': info.maxRecipients,
      'toll_free_senders': info.tollFreeSenders,
      'attachments': attachments != null ? attachmentsInfoToMap(attachments) : null,
    };
  }

  SmsInfo smsInfoFromMap(Map<String, dynamic> map) {
    return SmsInfo(
      tollFreeSenders: map['toll_free_senders'] != false,
      attachments: map['attachments'] is Map<String, dynamic> ? attachmentsInfoFromMap(map['attachments']) : null,
    );
  }

  Map<String, dynamic> smsInfoToMap(SmsInfo info) {
    final attachments = info.attachments;
    return {
      'toll_free_senders': info.tollFreeSenders,
      'attachments': attachments != null ? attachmentsInfoToMap(attachments) : null,
    };
  }

  Map<String, dynamic> coreInfoToMap(CoreInfo coreInfo) {
    return {
      'version': coreInfo.version.toString(),
      'ice_servers_configured': coreInfo.iceServersConfigured,
      'notification_deleted_retention_days': coreInfo.notificationDeletedRetentionDays,
      'mobile_remote_logging': coreInfo.mobileRemoteLogging != null
          ? mobileRemoteLoggingInfoToMap(coreInfo.mobileRemoteLogging!)
          : null,
      'conference_video': coreInfo.conferenceVideo,
      'decline_update': coreInfo.declineUpdate,
      'messaging': messagingInfoToMap(coreInfo.messaging),
    };
  }

  MobileRemoteLoggingInfo mobileRemoteLoggingInfoFromMap(Map<String, dynamic> map) {
    final expiresAt = map['expires_at'] as String?;
    return MobileRemoteLoggingInfo(
      available: map['available'] == true,
      enabled: map['enabled'] == true,
      level: map['level'] as String?,
      anonymization: map['anonymization'] != false,
      expiresAt: expiresAt != null ? DateTime.tryParse(expiresAt) : null,
      path: map['path'] as String?,
    );
  }

  Map<String, dynamic> mobileRemoteLoggingInfoToMap(MobileRemoteLoggingInfo info) {
    return {
      'available': info.available,
      'enabled': info.enabled,
      'level': info.level,
      'anonymization': info.anonymization,
      'expires_at': info.expiresAt?.toUtc().toIso8601String(),
      'path': info.path,
    };
  }

  PostgresInfo postgresInfoFromMap(Map<String, dynamic> map) {
    return PostgresInfo(version: map['version']);
  }

  Map<String, dynamic> postgresInfoToMap(PostgresInfo postgresInfo) {
    return {'version': postgresInfo.version};
  }

  JanusInfo janusInfoFromMap(Map<String, dynamic> map) {
    return JanusInfo(
      plugins: map['plugins'] != null ? pluginsFromMap(map['plugins']) : null,
      transports: map['transports'] != null ? transportsFromMap(map['transports']) : null,
      version: map['version'],
    );
  }

  Map<String, dynamic> janusInfoToMap(JanusInfo janusInfo) {
    return {
      'plugins': janusInfo.plugins != null ? pluginsToMap(janusInfo.plugins!) : null,
      'transports': janusInfo.transports != null ? transportsToMap(janusInfo.transports!) : null,
      'version': janusInfo.version,
    };
  }

  Plugins pluginsFromMap(Map<String, dynamic> map) {
    return Plugins(sip: map['sip'] != null ? sipFromMap(map['sip']) : null);
  }

  Map<String, dynamic> pluginsToMap(Plugins plugins) {
    return {'sip': plugins.sip != null ? sipToMap(plugins.sip!) : null};
  }

  SipVersion sipFromMap(Map<String, dynamic> map) {
    return SipVersion(version: map['version']);
  }

  Map<String, dynamic> sipToMap(SipVersion sip) {
    return {'version': sip.version};
  }

  Transports transportsFromMap(Map<String, dynamic> map) {
    return Transports(websocket: map['websocket'] != null ? websocketFromMap(map['websocket']) : null);
  }

  Map<String, dynamic> transportsToMap(Transports transports) {
    return {'websocket': transports.websocket != null ? websocketToMap(transports.websocket!) : null};
  }

  Websocket websocketFromMap(Map<String, dynamic> map) {
    return Websocket(version: map['version']);
  }

  Map<String, dynamic> websocketToMap(Websocket websocket) {
    return {'version': websocket.version};
  }

  GorushInfo gorushInfoFromMap(Map<String, dynamic> map) {
    return GorushInfo(version: map['version']);
  }

  Map<String, dynamic> gorushInfoToMap(GorushInfo gorushInfo) {
    return {'version': gorushInfo.version};
  }

  AdapterInfo adapterInfoFromMap(Map<String, dynamic> map) {
    return AdapterInfo(
      name: map['name'],
      version: map['version'],
      supported: map['supported'] != null ? List<String>.from(map['supported']) : null,
      custom: map['custom'],
    );
  }

  Map<String, dynamic> adapterInfoToMap(AdapterInfo adapterInfo) {
    return {
      'name': adapterInfo.name,
      'version': adapterInfo.version,
      'supported': adapterInfo.supported,
      'custom': adapterInfo.custom,
    };
  }
}
