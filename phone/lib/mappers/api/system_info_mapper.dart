import 'package:api/api.dart' as api;

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/version_utils.dart';

mixin SystemInfoApiMapper {
  WebtritSystemInfo systemInfoFromApi(api.SystemInfo systemInfo) {
    return WebtritSystemInfo(
      core: coreInfoFromApi(systemInfo.core),
      postgres: postgresInfoFromApi(systemInfo.postgres),
      adapter: systemInfo.adapter != null ? adapterInfoFromApi(systemInfo.adapter!) : null,
      janus: systemInfo.janus != null ? janusInfoFromApi(systemInfo.janus!) : null,
      gorush: systemInfo.gorush != null ? gorushInfoFromApi(systemInfo.gorush!) : null,
      minSupportedAppVersion: tryParseVersion(systemInfo.minSupportedAppVersion),
      bundleVersion: systemInfo.bundleVersion,
    );
  }

  CoreInfo coreInfoFromApi(api.CoreInfo coreInfo) {
    return CoreInfo(
      version: coreInfo.version,
      iceServersConfigured: coreInfo.iceServersConfigured ?? false,
      notificationDeletedRetentionDays: coreInfo.notificationDeletedRetentionDays,
      mobileRemoteLogging: coreInfo.mobileRemoteLogging != null
          ? mobileRemoteLoggingInfoFromApi(coreInfo.mobileRemoteLogging!)
          : null,
      conferenceVideo: coreInfo.conferenceVideo ?? false,
      declineUpdate: coreInfo.declineUpdate ?? false,
      messaging: coreInfo.messaging != null ? messagingInfoFromApi(coreInfo.messaging!) : MessagingInfo.none,
    );
  }

  MessagingInfo messagingInfoFromApi(api.MessagingInfo info) {
    return MessagingInfo(
      chat: ChatMessagingInfo(attachments: attachmentsInfoFromApi(info.chat?.attachments)),
      sms: info.sms != null ? smsInfoFromApi(info.sms!) : SmsInfo.none,
      groupMms: info.groupMms != null ? groupMmsInfoFromApi(info.groupMms!) : GroupMmsInfo.none,
    );
  }

  AttachmentsInfo? attachmentsInfoFromApi(api.AttachmentsInfo? info) {
    if (info == null) return null;
    final image = info.encoding?.image;
    final video = info.encoding?.video;
    return AttachmentsInfo(
      kinds: info.kinds,
      maxCount: info.maxCount,
      maxFileSize: info.maxFileSize,
      maxMessageSize: info.maxMessageSize,
      tollFreeMaxMessageSize: info.tollFreeMaxMessageSize,
      maxVideoDurationMs: info.maxVideoDurationMs,
      maxAudioDurationMs: info.maxAudioDurationMs,
      imageEncoding: image != null ? ImageEncoding.bounded(maxSide: image.maxSide, quality: image.quality) : null,
      videoEncoding: video != null
          ? VideoEncoding.bounded(
              maxSide: video.maxSide,
              videoBitrate: video.videoBitrate,
              audioBitrate: video.audioBitrate,
            )
          : null,
    );
  }

  GroupMmsInfo groupMmsInfoFromApi(api.GroupMmsInfo info) {
    return GroupMmsInfo(
      available: info.available ?? false,
      maxRecipients: info.maxRecipients,
      tollFreeSenders: info.tollFreeSenders ?? true,
      attachments: attachmentsInfoFromApi(info.attachments),
    );
  }

  SmsInfo smsInfoFromApi(api.SmsInfo info) {
    return SmsInfo(
      tollFreeSenders: info.tollFreeSenders ?? true,
      attachments: attachmentsInfoFromApi(info.attachments),
    );
  }

  MobileRemoteLoggingInfo mobileRemoteLoggingInfoFromApi(api.MobileRemoteLoggingInfo info) {
    return MobileRemoteLoggingInfo(
      available: info.available ?? false,
      enabled: info.enabled ?? false,
      level: info.level,
      anonymization: info.anonymization ?? true,
      expiresAt: info.expiresAt,
      path: info.path,
    );
  }

  AdapterInfo adapterInfoFromApi(api.AdapterInfo adapterInfo) {
    return AdapterInfo(
      name: adapterInfo.name,
      version: adapterInfo.version,
      supported: adapterInfo.supported,
      custom: adapterInfo.custom,
    );
  }

  PostgresInfo postgresInfoFromApi(api.PostgresInfo postgresInfo) {
    return PostgresInfo(version: postgresInfo.version);
  }

  JanusInfo janusInfoFromApi(api.JanusInfo janusInfo) {
    return JanusInfo(
      plugins: janusInfo.plugins != null ? pluginsFromApi(janusInfo.plugins!) : null,
      transports: janusInfo.transports != null ? transportsFromApi(janusInfo.transports!) : null,
      version: janusInfo.version,
    );
  }

  Plugins pluginsFromApi(api.Plugins plugins) {
    return Plugins(sip: plugins.sip != null ? sipFromApi(plugins.sip!) : null);
  }

  SipVersion sipFromApi(api.SipVersion sip) {
    return SipVersion(version: sip.version);
  }

  Transports transportsFromApi(api.Transports transports) {
    return Transports(websocket: transports.websocket != null ? websocketFromApi(transports.websocket!) : null);
  }

  Websocket websocketFromApi(api.Websocket websocket) {
    return Websocket(version: websocket.version);
  }

  GorushInfo gorushInfoFromApi(api.GorushInfo gorushInfo) {
    return GorushInfo(version: gorushInfo.version);
  }
}
