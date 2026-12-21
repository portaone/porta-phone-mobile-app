import 'package:material_ui/material_ui.dart' hide Notification;

import 'package:webtrit_phone/app/notifications/models/notification.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import 'attachment_checks.dart';

/// What messaging says to the user through the notifications channel.
sealed class MessagingNotification extends MessageNotification {
  const MessagingNotification();
}

/// A request on a conversation of any kind - a chat, an SMS or a group MMS
/// conversation; muting or unmuting it - that did not go through: the
/// messaging connection is down, or the core did not answer it. Said, because
/// the control the user touched otherwise looks as if it did nothing.
final class ConversationActionFailedNotification extends MessagingNotification {
  const ConversationActionFailedNotification();

  @override
  String l10n(BuildContext context) => context.l10n.messaging_Conversation_actionFailed;
}

/// A picked file was not taken into the message, for [refusal].
final class AttachmentRefusedNotification extends MessagingNotification {
  const AttachmentRefusedNotification(this.refusal, {this.recorded = false});

  final AttachmentRefusal refusal;

  /// Whether the refused file is a voice message the user has just recorded
  /// rather than a picked file: a length is then said of the recording.
  final bool recorded;

  @override
  String l10n(BuildContext context) => switch (refusal) {
    AttachmentRefusal.kindNotAllowed => context.l10n.messaging_MessageListView_attachmentKindNotAllowed,
    AttachmentRefusal.tooLarge => context.l10n.messaging_MessageListView_attachmentTooLarge,
    AttachmentRefusal.tooLong when recorded => context.l10n.messaging_MessageListView_attachmentTooLong,
    AttachmentRefusal.tooLong => context.l10n.messaging_MessageListView_attachmentFileTooLong,
    AttachmentRefusal.formatNotSupported => context.l10n.messaging_MessageListView_attachmentFormatNotSupported,
  };
}

/// The files of a message could not be brought to the device for what the
/// user asked to do with them.
final class AttachmentDownloadFailedNotification extends MessagingNotification {
  const AttachmentDownloadFailedNotification();

  @override
  String l10n(BuildContext context) => context.l10n.messaging_Attachment_downloadFailed;
}

/// A picked file could not be read, or the picker could not be opened.
final class AttachmentUnreadableNotification extends MessagingNotification {
  const AttachmentUnreadableNotification();

  @override
  String l10n(BuildContext context) => context.l10n.messaging_MessageListView_attachmentUnreadable;
}

/// The user asked to record a voice message and the app may not use the
/// microphone.
final class MicrophoneDeniedNotification extends MessagingNotification {
  const MicrophoneDeniedNotification();

  @override
  String l10n(BuildContext context) => context.l10n.messaging_MessageListView_microphoneDenied;
}

/// The user asked to take a photo or record a video and the app may not use
/// the camera.
final class CameraDeniedNotification extends MessagingNotification {
  const CameraDeniedNotification();

  @override
  String l10n(BuildContext context) => context.l10n.messaging_MessageListView_cameraDenied;
}

/// A voice message could not be recorded.
final class VoiceRecordingFailedNotification extends MessagingNotification {
  const VoiceRecordingFailedNotification();

  @override
  String l10n(BuildContext context) => context.l10n.messaging_MessageListView_voiceFailed;
}
