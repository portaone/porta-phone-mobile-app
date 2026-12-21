// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'system_info.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SystemInfo _$SystemInfoFromJson(Map<String, dynamic> json) => SystemInfo(
  core: CoreInfo.fromJson(json['core'] as Map<String, dynamic>),
  postgres: PostgresInfo.fromJson(json['postgres'] as Map<String, dynamic>),
  adapter: json['adapter'] == null
      ? null
      : AdapterInfo.fromJson(json['adapter'] as Map<String, dynamic>),
  janus: json['janus'] == null
      ? null
      : JanusInfo.fromJson(json['janus'] as Map<String, dynamic>),
  gorush: json['gorush'] == null
      ? null
      : GorushInfo.fromJson(json['gorush'] as Map<String, dynamic>),
  minSupportedAppVersion: json['min_supported_app_version'] as String?,
  bundleVersion: json['bundle_version'] as String?,
);

Map<String, dynamic> _$SystemInfoToJson(SystemInfo instance) =>
    <String, dynamic>{
      'core': instance.core.toJson(),
      'postgres': instance.postgres.toJson(),
      'adapter': instance.adapter?.toJson(),
      'janus': instance.janus?.toJson(),
      'gorush': instance.gorush?.toJson(),
      'min_supported_app_version': instance.minSupportedAppVersion,
      'bundle_version': instance.bundleVersion,
    };

CoreInfo _$CoreInfoFromJson(Map<String, dynamic> json) => CoreInfo(
  version: const VersionConverter().fromJson(json['version'] as String),
  iceServersConfigured: json['ice_servers_configured'] as bool?,
  notificationDeletedRetentionDays:
      (json['notification_deleted_retention_days'] as num?)?.toInt(),
  mobileRemoteLogging: _mobileRemoteLoggingFromJson(
    json['mobile_remote_logging'],
  ),
  conferenceVideo: json['conference_video'] as bool?,
  declineUpdate: json['decline_update'] as bool?,
  messaging: _messagingFromJson(json['messaging']),
);

Map<String, dynamic> _$CoreInfoToJson(CoreInfo instance) => <String, dynamic>{
  'version': const VersionConverter().toJson(instance.version),
  'ice_servers_configured': instance.iceServersConfigured,
  'notification_deleted_retention_days':
      instance.notificationDeletedRetentionDays,
  'mobile_remote_logging': instance.mobileRemoteLogging?.toJson(),
  'conference_video': instance.conferenceVideo,
  'decline_update': instance.declineUpdate,
  'messaging': instance.messaging?.toJson(),
};

MessagingInfo _$MessagingInfoFromJson(Map<String, dynamic> json) =>
    MessagingInfo(
      chat: _chatFromJson(json['chat']),
      sms: _smsFromJson(json['sms']),
      groupMms: _groupMmsFromJson(json['group_mms']),
    );

Map<String, dynamic> _$MessagingInfoToJson(MessagingInfo instance) =>
    <String, dynamic>{
      'chat': instance.chat?.toJson(),
      'sms': instance.sms?.toJson(),
      'group_mms': instance.groupMms?.toJson(),
    };

ChatMessagingInfo _$ChatMessagingInfoFromJson(Map<String, dynamic> json) =>
    ChatMessagingInfo(attachments: _attachmentsFromJson(json['attachments']));

Map<String, dynamic> _$ChatMessagingInfoToJson(ChatMessagingInfo instance) =>
    <String, dynamic>{'attachments': instance.attachments?.toJson()};

AttachmentsInfo _$AttachmentsInfoFromJson(Map<String, dynamic> json) =>
    AttachmentsInfo(
      kinds:
          (json['kinds'] as List<dynamic>?)?.map((e) => e as String).toList() ??
          const [],
      maxCount: (json['max_count'] as num?)?.toInt(),
      maxFileSize: (json['max_file_size'] as num?)?.toInt(),
      maxMessageSize: (json['max_message_size'] as num?)?.toInt(),
      tollFreeMaxMessageSize: (json['toll_free_max_message_size'] as num?)
          ?.toInt(),
      maxVideoDurationMs: (json['max_video_duration_ms'] as num?)?.toInt(),
      maxAudioDurationMs: (json['max_audio_duration_ms'] as num?)?.toInt(),
      encoding: json['encoding'] == null
          ? null
          : AttachmentsEncodingInfo.fromJson(
              json['encoding'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$AttachmentsInfoToJson(AttachmentsInfo instance) =>
    <String, dynamic>{
      'kinds': instance.kinds,
      'max_count': instance.maxCount,
      'max_file_size': instance.maxFileSize,
      'max_message_size': instance.maxMessageSize,
      'toll_free_max_message_size': instance.tollFreeMaxMessageSize,
      'max_video_duration_ms': instance.maxVideoDurationMs,
      'max_audio_duration_ms': instance.maxAudioDurationMs,
      'encoding': instance.encoding?.toJson(),
    };

AttachmentsEncodingInfo _$AttachmentsEncodingInfoFromJson(
  Map<String, dynamic> json,
) => AttachmentsEncodingInfo(
  image: json['image'] == null
      ? null
      : ImageEncodingInfo.fromJson(json['image'] as Map<String, dynamic>),
  video: json['video'] == null
      ? null
      : VideoEncodingInfo.fromJson(json['video'] as Map<String, dynamic>),
);

Map<String, dynamic> _$AttachmentsEncodingInfoToJson(
  AttachmentsEncodingInfo instance,
) => <String, dynamic>{
  'image': instance.image?.toJson(),
  'video': instance.video?.toJson(),
};

ImageEncodingInfo _$ImageEncodingInfoFromJson(Map<String, dynamic> json) =>
    ImageEncodingInfo(
      maxSide: (json['max_side'] as num?)?.toInt(),
      quality: (json['quality'] as num?)?.toInt(),
    );

Map<String, dynamic> _$ImageEncodingInfoToJson(ImageEncodingInfo instance) =>
    <String, dynamic>{
      'max_side': instance.maxSide,
      'quality': instance.quality,
    };

VideoEncodingInfo _$VideoEncodingInfoFromJson(Map<String, dynamic> json) =>
    VideoEncodingInfo(
      maxSide: (json['max_side'] as num?)?.toInt(),
      videoBitrate: (json['video_bitrate'] as num?)?.toInt(),
      audioBitrate: (json['audio_bitrate'] as num?)?.toInt(),
    );

Map<String, dynamic> _$VideoEncodingInfoToJson(VideoEncodingInfo instance) =>
    <String, dynamic>{
      'max_side': instance.maxSide,
      'video_bitrate': instance.videoBitrate,
      'audio_bitrate': instance.audioBitrate,
    };

GroupMmsInfo _$GroupMmsInfoFromJson(Map<String, dynamic> json) => GroupMmsInfo(
  available: json['available'] as bool?,
  maxRecipients: (json['max_recipients'] as num?)?.toInt(),
  tollFreeSenders: _lenientBoolFromJson(json['toll_free_senders']),
  attachments: _attachmentsFromJson(json['attachments']),
);

Map<String, dynamic> _$GroupMmsInfoToJson(GroupMmsInfo instance) =>
    <String, dynamic>{
      'available': instance.available,
      'max_recipients': instance.maxRecipients,
      'toll_free_senders': instance.tollFreeSenders,
      'attachments': instance.attachments?.toJson(),
    };

SmsInfo _$SmsInfoFromJson(Map<String, dynamic> json) => SmsInfo(
  tollFreeSenders: json['toll_free_senders'] as bool?,
  attachments: _attachmentsFromJson(json['attachments']),
);

Map<String, dynamic> _$SmsInfoToJson(SmsInfo instance) => <String, dynamic>{
  'toll_free_senders': instance.tollFreeSenders,
  'attachments': instance.attachments?.toJson(),
};

MobileRemoteLoggingInfo _$MobileRemoteLoggingInfoFromJson(
  Map<String, dynamic> json,
) => MobileRemoteLoggingInfo(
  available: json['available'] as bool?,
  enabled: json['enabled'] as bool?,
  level: json['level'] as String?,
  anonymization: json['anonymization'] as bool?,
  expiresAt: json['expires_at'] == null
      ? null
      : DateTime.parse(json['expires_at'] as String),
  path: json['path'] as String?,
);

Map<String, dynamic> _$MobileRemoteLoggingInfoToJson(
  MobileRemoteLoggingInfo instance,
) => <String, dynamic>{
  'available': instance.available,
  'enabled': instance.enabled,
  'level': instance.level,
  'anonymization': instance.anonymization,
  'expires_at': instance.expiresAt?.toIso8601String(),
  'path': instance.path,
};

PostgresInfo _$PostgresInfoFromJson(Map<String, dynamic> json) =>
    PostgresInfo(version: json['version'] as String?);

Map<String, dynamic> _$PostgresInfoToJson(PostgresInfo instance) =>
    <String, dynamic>{'version': instance.version};

AdapterInfo _$AdapterInfoFromJson(Map<String, dynamic> json) => AdapterInfo(
  name: json['name'] as String?,
  version: json['version'] as String?,
  supported: (json['supported'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
  custom: json['custom'] as Map<String, dynamic>?,
);

Map<String, dynamic> _$AdapterInfoToJson(AdapterInfo instance) =>
    <String, dynamic>{
      'name': instance.name,
      'version': instance.version,
      'supported': instance.supported,
      'custom': instance.custom,
    };

JanusInfo _$JanusInfoFromJson(Map<String, dynamic> json) => JanusInfo(
  plugins: json['plugins'] == null
      ? null
      : Plugins.fromJson(json['plugins'] as Map<String, dynamic>),
  transports: json['transports'] == null
      ? null
      : Transports.fromJson(json['transports'] as Map<String, dynamic>),
  version: json['version'] as String?,
);

Map<String, dynamic> _$JanusInfoToJson(JanusInfo instance) => <String, dynamic>{
  'plugins': instance.plugins?.toJson(),
  'transports': instance.transports?.toJson(),
  'version': instance.version,
};

GorushInfo _$GorushInfoFromJson(Map<String, dynamic> json) =>
    GorushInfo(version: json['version'] as String?);

Map<String, dynamic> _$GorushInfoToJson(GorushInfo instance) =>
    <String, dynamic>{'version': instance.version};

Transports _$TransportsFromJson(Map<String, dynamic> json) => Transports(
  websocket: json['websocket'] == null
      ? null
      : Websocket.fromJson(json['websocket'] as Map<String, dynamic>),
);

Map<String, dynamic> _$TransportsToJson(Transports instance) =>
    <String, dynamic>{'websocket': instance.websocket?.toJson()};

Websocket _$WebsocketFromJson(Map<String, dynamic> json) =>
    Websocket(version: json['version'] as String?);

Map<String, dynamic> _$WebsocketToJson(Websocket instance) => <String, dynamic>{
  'version': instance.version,
};

Plugins _$PluginsFromJson(Map<String, dynamic> json) => Plugins(
  sip: json['sip'] == null
      ? null
      : SipVersion.fromJson(json['sip'] as Map<String, dynamic>),
);

Map<String, dynamic> _$PluginsToJson(Plugins instance) => <String, dynamic>{
  'sip': instance.sip?.toJson(),
};

SipVersion _$SipVersionFromJson(Map<String, dynamic> json) =>
    SipVersion(version: json['version'] as String?);

Map<String, dynamic> _$SipVersionToJson(SipVersion instance) =>
    <String, dynamic>{'version': instance.version};
