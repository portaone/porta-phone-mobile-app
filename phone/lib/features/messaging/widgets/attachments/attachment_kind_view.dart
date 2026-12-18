import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

/// How a kind of attachment is named and drawn where there is no picture of
/// the file itself.
extension AttachmentKindView on AttachmentKind {
  IconData get icon => switch (this) {
    AttachmentKind.image => Icons.image_outlined,
    AttachmentKind.video => Icons.videocam_outlined,
    AttachmentKind.voice => Icons.mic_none,
    AttachmentKind.audio => Icons.audiotrack,
    AttachmentKind.document => Icons.description_outlined,
    AttachmentKind.contact => Icons.person_outline,
    AttachmentKind.file => Icons.insert_drive_file_outlined,
  };

  String label(AppLocalizations l10n) => switch (this) {
    AttachmentKind.image => l10n.messaging_Attachment_photo,
    AttachmentKind.video => l10n.messaging_Attachment_video,
    AttachmentKind.voice => l10n.messaging_Attachment_voice,
    AttachmentKind.audio => l10n.messaging_Attachment_audio,
    AttachmentKind.document => l10n.messaging_Attachment_document,
    AttachmentKind.contact => l10n.messaging_Attachment_contact,
    AttachmentKind.file => l10n.messaging_Attachment_file,
  };
}

/// A length of a video or a sound as a tile or a row shows it: "0:42",
/// "12:05", "1:02:03".
String formatAttachmentDuration(int durationMs) {
  final total = Duration(milliseconds: durationMs).inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = (total % 60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:${minutes.toString().padLeft(2, '0')}:$seconds' : '$minutes:$seconds';
}

/// What the files of a message are said as where they are not drawn - a line
/// of the list of conversations, a quote, a watch: one by its kind, a
/// document or a file with its name, several by their count. Null for a
/// message with none.
String? attachmentsLine(AppLocalizations l10n, List<({AttachmentKind kind, String? fileName})> files) {
  if (files.isEmpty) return null;
  if (files.length > 1) return l10n.messaging_Attachment_several(files.length);

  final (:kind, :fileName) = files.single;
  final named = kind == AttachmentKind.document || kind == AttachmentKind.file;
  final label = kind.label(l10n);
  return named && fileName != null && fileName.isNotEmpty ? '$label: $fileName' : label;
}

extension MessageAttachmentsLine on List<MessageAttachment> {
  /// [attachmentsLine] of the files of a stored message.
  String? line(AppLocalizations l10n) =>
      attachmentsLine(l10n, [for (final attachment in this) (kind: attachment.kind, fileName: attachment.fileName)]);

  /// The text of a message as one line: its own, or with none its files.
  String textOr(AppLocalizations l10n, String content) => content.isNotEmpty ? content : line(l10n) ?? content;
}

extension OutboxAttachmentsLine on List<OutboxAttachment> {
  /// [attachmentsLine] of the files of a message not sent yet.
  String? line(AppLocalizations l10n) =>
      attachmentsLine(l10n, [for (final file in this) (kind: file.kind, fileName: file.fileName)]);

  /// The text of a message as one line: its own, or with none its files.
  String textOr(AppLocalizations l10n, String content) => content.isNotEmpty ? content : line(l10n) ?? content;
}
