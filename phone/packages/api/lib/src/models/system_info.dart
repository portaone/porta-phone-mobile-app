import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:pub_semver/pub_semver.dart';

import 'converters/converters.dart';

part 'system_info.freezed.dart';

part 'system_info.g.dart';

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SystemInfo with _$SystemInfo {
  const SystemInfo({
    required this.core,
    required this.postgres,
    this.adapter,
    this.janus,
    this.gorush,
    this.minSupportedAppVersion,
    this.bundleVersion,
  });

  final CoreInfo core;

  final PostgresInfo postgres;

  final AdapterInfo? adapter;

  final JanusInfo? janus;

  final GorushInfo? gorush;

  /// Optional minimum app version the backend declares it supports, as a raw
  /// semver string (JSON key `min_supported_app_version`). `null` = not
  /// enforced. Kept as a `String?` here so the API layer stays a dumb
  /// transport; the domain mapper parses it into a [Version].
  final String? minSupportedAppVersion;

  /// Optional version of the deployment bundle (JSON key `bundle_version`),
  /// e.g. the Add-on Mart package version. `null` = not configured on the
  /// backend. Kept as a raw string: the bundle version format is not
  /// guaranteed to be semver.
  final String? bundleVersion;

  factory SystemInfo.fromJson(Map<String, Object?> json) => _$SystemInfoFromJson(json);

  Map<String, Object?> toJson() => _$SystemInfoToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class CoreInfo with _$CoreInfo {
  const CoreInfo({
    @VersionConverter() required this.version,
    this.iceServersConfigured,
    this.notificationDeletedRetentionDays,
    this.mobileRemoteLogging,
    this.conferenceVideo,
    this.declineUpdate,
    this.messaging,
  });

  @VersionConverter()
  final Version version;

  /// Whether the deployment bundles its own STUN/TURN servers, served by
  /// `GET /api/v1/user/ice-servers` (JSON key `ice_servers_configured`).
  /// `null` = the core does not report the capability, i.e. it has none.
  final bool? iceServersConfigured;

  /// For how many days the core reports a deleted notification in the
  /// notification updates (JSON key `notification_deleted_retention_days`):
  /// the deployment's notification retention, `0` = without limit. A copy of
  /// the notifications not brought up to date for longer may hold some that
  /// were deleted since. `null` = the core does not report deleted
  /// notifications at all.
  final int? notificationDeletedRetentionDays;

  /// Whether and how the app sends its logs to the core (JSON key
  /// `mobile_remote_logging`). `null` = the core does not offer remote
  /// logging, or sent a block that cannot be read; the app treats both as
  /// disabled.
  @JsonKey(fromJson: _mobileRemoteLoggingFromJson)
  final MobileRemoteLoggingInfo? mobileRemoteLogging;

  /// Whether conferences carry video and screen sharing (JSON key
  /// `conference_video`): conferences are on and the media server loads its
  /// video room. A hint, not a guarantee: a conference whose video room could
  /// not be made goes on with audio only. `null` = the core predates it.
  final bool? conferenceVideo;

  /// Whether the core and its media server take `decline_update`, the refusal
  /// of an update of the far end (JSON key `decline_update`). `null` = the
  /// core predates the request, and closes the signaling on it.
  final bool? declineUpdate;

  /// What each kind of conversation offers (JSON key `messaging`). `null` =
  /// the core predates it, or sent something that is not an object; the app
  /// then reads every kind as a core that says nothing of it.
  @JsonKey(fromJson: _messagingFromJson)
  final MessagingInfo? messaging;

  factory CoreInfo.fromJson(Map<String, Object?> json) => _$CoreInfoFromJson(json);

  Map<String, Object?> toJson() => _$CoreInfoToJson(this);
}

/// Reads `mobile_remote_logging` without letting a malformed block - a date
/// that does not parse, a flag sent as a string - fail the whole system info:
/// such a block turns remote logging off, and everything else still works.
MobileRemoteLoggingInfo? _mobileRemoteLoggingFromJson(Object? json) {
  if (json is! Map<String, Object?>) return null;
  try {
    return MobileRemoteLoggingInfo.fromJson(json);
  } catch (_) {
    return null;
  }
}

/// Reads `messaging` the way [_mobileRemoteLoggingFromJson] reads its block.
/// Each kind inside is read on its own, so one that cannot be read does not
/// take the others with it.
MessagingInfo? _messagingFromJson(Object? json) {
  if (json is! Map<String, Object?>) return null;
  try {
    return MessagingInfo.fromJson(json);
  } catch (_) {
    return null;
  }
}

/// Reads `chat` the way [_groupMmsFromJson] reads its block: a block that
/// cannot be read is as if the core sent none.
ChatMessagingInfo? _chatFromJson(Object? json) {
  if (json is! Map<String, Object?>) return null;
  try {
    return ChatMessagingInfo.fromJson(json);
  } catch (_) {
    return null;
  }
}

/// Reads `attachments` of a kind of conversation: null, or a block that cannot
/// be read, means the kind carries none.
AttachmentsInfo? _attachmentsFromJson(Object? json) {
  if (json is! Map<String, Object?>) return null;
  try {
    return AttachmentsInfo.fromJson(json);
  } catch (_) {
    return null;
  }
}

/// Reads `group_mms` the way [_mobileRemoteLoggingFromJson] reads its block:
/// a block that cannot be read turns groups off and leaves the rest working.
GroupMmsInfo? _groupMmsFromJson(Object? json) {
  if (json is! Map<String, Object?>) return null;
  try {
    return GroupMmsInfo.fromJson(json);
  } catch (_) {
    return null;
  }
}

/// Reads `sms` the way [_groupMmsFromJson] reads its block: a block that
/// cannot be read is as if the core sent none.
SmsInfo? _smsFromJson(Object? json) {
  if (json is! Map<String, Object?>) return null;
  try {
    return SmsInfo.fromJson(json);
  } catch (_) {
    return null;
  }
}

/// A flag that is a bool or absent: anything else reads as absent.
bool? _lenientBoolFromJson(Object? json) => json is bool ? json : null;

/// What the core says about each kind of conversation, one object per kind.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MessagingInfo {
  const MessagingInfo({this.chat, this.sms, this.groupMms});

  /// What a chat offers (JSON key `chat`). `null` = the core predates it, or
  /// sent a block that cannot be read; a chat then carries no attachments.
  @JsonKey(fromJson: _chatFromJson)
  final ChatMessagingInfo? chat;

  /// What a one-to-one SMS may be sent from (JSON key `sms`). `null` = the
  /// core predates it, or sent a block that cannot be read; the app then
  /// allows every number of the user, and the core still refuses what it must.
  @JsonKey(fromJson: _smsFromJson)
  final SmsInfo? sms;

  /// Whether the SMS provider sends group MMS, and to how many recipients
  /// (JSON key `group_mms`). `null` = the core predates group MMS, or sent a
  /// block that cannot be read; the app offers no groups for either.
  @JsonKey(fromJson: _groupMmsFromJson)
  final GroupMmsInfo? groupMms;

  factory MessagingInfo.fromJson(Map<String, Object?> json) => _$MessagingInfoFromJson(json);

  Map<String, Object?> toJson() => _$MessagingInfoToJson(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MessagingInfo && other.chat == chat && other.sms == sms && other.groupMms == groupMms;

  @override
  int get hashCode => Object.hash(chat, sms, groupMms);

  @override
  String toString() => 'MessagingInfo(chat: $chat, sms: $sms, groupMms: $groupMms)';
}

/// What the core says about chats.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ChatMessagingInfo {
  const ChatMessagingInfo({this.attachments});

  /// What a chat message may carry; null when chats carry no files.
  @JsonKey(fromJson: _attachmentsFromJson)
  final AttachmentsInfo? attachments;

  factory ChatMessagingInfo.fromJson(Map<String, Object?> json) => _$ChatMessagingInfoFromJson(json);

  Map<String, Object?> toJson() => _$ChatMessagingInfoToJson(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ChatMessagingInfo && other.attachments == attachments;

  @override
  int get hashCode => attachments.hashCode;

  @override
  String toString() => 'ChatMessagingInfo(attachments: $attachments)';
}

/// What a message of one kind of conversation may carry, and the limits a
/// client checks before any work. One shape for every kind.
@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class AttachmentsInfo with _$AttachmentsInfo {
  const AttachmentsInfo({
    this.kinds = const [],
    this.maxCount,
    this.maxFileSize,
    this.maxMessageSize,
    this.tollFreeMaxMessageSize,
    this.maxVideoDurationMs,
    this.maxAudioDurationMs,
    this.encoding,
  });

  /// The kinds of attachment a message may carry, in the core's words.
  final List<String> kinds;

  /// The most attachments of one message.
  final int? maxCount;

  /// One file, bytes; null for no such limit.
  final int? maxFileSize;

  /// All files of a message together, bytes; null for no such limit.
  final int? maxMessageSize;

  /// The same for a message sent from a toll-free number, where the core
  /// sets another size for it; null when [maxMessageSize] holds for every
  /// sender.
  final int? tollFreeMaxMessageSize;

  final int? maxVideoDurationMs;

  final int? maxAudioDurationMs;

  /// The compression the sender applies; null where it is counted from
  /// [maxMessageSize] instead.
  final AttachmentsEncodingInfo? encoding;

  factory AttachmentsInfo.fromJson(Map<String, Object?> json) => _$AttachmentsInfoFromJson(json);

  Map<String, Object?> toJson() => _$AttachmentsInfoToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class AttachmentsEncodingInfo with _$AttachmentsEncodingInfo {
  const AttachmentsEncodingInfo({this.image, this.video});

  final ImageEncodingInfo? image;

  final VideoEncodingInfo? video;

  factory AttachmentsEncodingInfo.fromJson(Map<String, Object?> json) => _$AttachmentsEncodingInfoFromJson(json);

  Map<String, Object?> toJson() => _$AttachmentsEncodingInfoToJson(this);
}

/// A picture is sent as a JPEG of this longest side and quality.
@freezed
@JsonSerializable(fieldRename: FieldRename.snake)
class ImageEncodingInfo with _$ImageEncodingInfo {
  const ImageEncodingInfo({this.maxSide, this.quality});

  final int? maxSide;

  final int? quality;

  factory ImageEncodingInfo.fromJson(Map<String, Object?> json) => _$ImageEncodingInfoFromJson(json);

  Map<String, Object?> toJson() => _$ImageEncodingInfoToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake)
class VideoEncodingInfo with _$VideoEncodingInfo {
  const VideoEncodingInfo({this.maxSide, this.videoBitrate, this.audioBitrate});

  final int? maxSide;

  final int? videoBitrate;

  final int? audioBitrate;

  factory VideoEncodingInfo.fromJson(Map<String, Object?> json) => _$VideoEncodingInfoFromJson(json);

  Map<String, Object?> toJson() => _$VideoEncodingInfoToJson(this);
}

/// What the core says about group MMS conversations.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class GroupMmsInfo {
  const GroupMmsInfo({this.available, this.maxRecipients, this.tollFreeSenders, this.attachments});

  /// Whether the SMS provider sends groups at all.
  final bool? available;

  /// The most recipients a new group may have; null when groups are not available.
  final int? maxRecipients;

  /// Whether a toll-free number of the user may start a group or write to one;
  /// null when the core does not say. Read on its own: a value that is not a
  /// bool is as if the core said nothing, rather than a block that cannot be
  /// read, which would turn groups off for a flag that only narrows them.
  @JsonKey(fromJson: _lenientBoolFromJson)
  final bool? tollFreeSenders;

  /// What a group message may carry; null when groups carry no files. Read on
  /// its own, as [tollFreeSenders]: a block that cannot be read leaves groups
  /// without files rather than turning them off.
  @JsonKey(fromJson: _attachmentsFromJson)
  final AttachmentsInfo? attachments;

  factory GroupMmsInfo.fromJson(Map<String, Object?> json) => _$GroupMmsInfoFromJson(json);

  Map<String, Object?> toJson() => _$GroupMmsInfoToJson(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GroupMmsInfo &&
          other.available == available &&
          other.maxRecipients == maxRecipients &&
          other.tollFreeSenders == tollFreeSenders &&
          other.attachments == attachments;

  @override
  int get hashCode => Object.hash(available, maxRecipients, tollFreeSenders, attachments);

  @override
  String toString() =>
      'GroupMmsInfo(available: $available, maxRecipients: $maxRecipients, tollFreeSenders: $tollFreeSenders, '
      'attachments: $attachments)';
}

/// What the core says about one-to-one SMS.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SmsInfo {
  const SmsInfo({this.tollFreeSenders, this.attachments});

  /// Whether a toll-free number of the user may send SMS; null when the core
  /// does not say.
  final bool? tollFreeSenders;

  /// What an SMS may carry; null when an SMS carries no files: no file store,
  /// or a provider that sends no MMS.
  @JsonKey(fromJson: _attachmentsFromJson)
  final AttachmentsInfo? attachments;

  factory SmsInfo.fromJson(Map<String, Object?> json) => _$SmsInfoFromJson(json);

  Map<String, Object?> toJson() => _$SmsInfoToJson(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SmsInfo && other.tollFreeSenders == tollFreeSenders && other.attachments == attachments;

  @override
  int get hashCode => Object.hash(tollFreeSenders, attachments);

  @override
  String toString() => 'SmsInfo(tollFreeSenders: $tollFreeSenders, attachments: $attachments)';
}

/// The remote logging settings the core hands out to the app.
///
/// Every field is nullable so that a core sending only part of the block is
/// still read; the app decides what a missing field means.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MobileRemoteLoggingInfo {
  const MobileRemoteLoggingInfo({
    this.available,
    this.enabled,
    this.level,
    this.anonymization,
    this.expiresAt,
    this.path,
  });

  /// Whether the deployment has a log receiver at all.
  final bool? available;

  /// Whether the app should send its logs now; already the effective value
  /// the core computed from its own settings.
  final bool? enabled;

  /// The lowest level to send, a `package:logging` level name (`INFO`, `FINE`, ...).
  final String? level;

  /// Whether personal data must be masked before a record leaves the device.
  final bool? anonymization;

  /// When the app must stop sending, even if it does not hear from the core again.
  final DateTime? expiresAt;

  /// Where the logs go, relative to the tenant URL of the core (`/mobile-logs`).
  final String? path;

  factory MobileRemoteLoggingInfo.fromJson(Map<String, Object?> json) => _$MobileRemoteLoggingInfoFromJson(json);

  Map<String, Object?> toJson() => _$MobileRemoteLoggingInfoToJson(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MobileRemoteLoggingInfo &&
          other.available == available &&
          other.enabled == enabled &&
          other.level == level &&
          other.anonymization == anonymization &&
          other.expiresAt == expiresAt &&
          other.path == path;

  @override
  int get hashCode => Object.hash(available, enabled, level, anonymization, expiresAt, path);

  @override
  String toString() =>
      'MobileRemoteLoggingInfo(available: $available, enabled: $enabled, level: $level, '
      'anonymization: $anonymization, expiresAt: $expiresAt, path: $path)';
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class PostgresInfo with _$PostgresInfo {
  const PostgresInfo({this.version});

  final String? version;

  factory PostgresInfo.fromJson(Map<String, Object?> json) => _$PostgresInfoFromJson(json);

  Map<String, Object?> toJson() => _$PostgresInfoToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class AdapterInfo with _$AdapterInfo {
  const AdapterInfo({this.name, this.version, this.supported, this.custom});

  final String? name;

  final String? version;

  final List<String>? supported;

  final Map<String, dynamic>? custom;

  factory AdapterInfo.fromJson(Map<String, Object?> json) => _$AdapterInfoFromJson(json);

  Map<String, Object?> toJson() => _$AdapterInfoToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class JanusInfo with _$JanusInfo {
  const JanusInfo({this.plugins, this.transports, this.version});

  final Plugins? plugins;

  final Transports? transports;

  final String? version;

  factory JanusInfo.fromJson(Map<String, Object?> json) => _$JanusInfoFromJson(json);

  Map<String, Object?> toJson() => _$JanusInfoToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class GorushInfo with _$GorushInfo {
  const GorushInfo({this.version});

  final String? version;

  factory GorushInfo.fromJson(Map<String, Object?> json) => _$GorushInfoFromJson(json);

  Map<String, Object?> toJson() => _$GorushInfoToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class Transports with _$Transports {
  const Transports({this.websocket});

  final Websocket? websocket;

  factory Transports.fromJson(Map<String, Object?> json) => _$TransportsFromJson(json);

  Map<String, Object?> toJson() => _$TransportsToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class Websocket with _$Websocket {
  const Websocket({this.version});

  final String? version;

  factory Websocket.fromJson(Map<String, Object?> json) => _$WebsocketFromJson(json);

  Map<String, Object?> toJson() => _$WebsocketToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class Plugins with _$Plugins {
  const Plugins({this.sip});

  final SipVersion? sip;

  factory Plugins.fromJson(Map<String, Object?> json) => _$PluginsFromJson(json);

  Map<String, Object?> toJson() => _$PluginsToJson(this);
}

@freezed
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SipVersion with _$SipVersion {
  const SipVersion({this.version});

  final String? version;

  factory SipVersion.fromJson(Map<String, Object?> json) => _$SipVersionFromJson(json);

  Map<String, Object?> toJson() => _$SipVersionToJson(this);
}
