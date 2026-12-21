import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/models/models.dart';

import 'album_layout.dart';
import 'attachment_on_screen_mark.dart';
import 'attachment_row.dart';
import 'audio_attachment_row.dart';
import 'attachment_tile.dart';
import 'contact_attachment_card.dart';
import 'voice_attachment_view.dart';

/// The pictures and videos of one message as its album: tiles placed by
/// [albumLayout] from their proportions.
class AttachmentAlbum extends StatelessWidget {
  const AttachmentAlbum({required this.ratios, required this.tileBuilder, super.key});

  /// Width over height of each item, in the order of the message.
  final List<double?> ratios;
  final Widget Function(BuildContext context, int index) tileBuilder;

  @override
  Widget build(BuildContext context) {
    final width = attachmentsWidthOf(context);
    final rects = albumLayout(ratios, width);

    return SizedBox(
      width: width,
      height: albumHeight(rects),
      child: Stack(
        children: [
          for (final (index, rect) in rects.indexed)
            Positioned.fromRect(rect: rect, child: tileBuilder(context, index)),
        ],
      ),
    );
  }
}

bool _isMedia(AttachmentKind kind) => kind == AttachmentKind.image || kind == AttachmentKind.video;

/// The files of a stored message in its bubble, each by its kind: the
/// pictures and videos together as an album, then the rest as rows, in the
/// order of the message.
///
/// Given the [conversation] and the time of its message, each file tells
/// [AttachmentsOnScreenRepository] that it is on screen while it is built.
class MessageAttachmentsView extends StatelessWidget {
  const MessageAttachmentsView({
    required this.attachments,
    required this.onOpenMedia,
    this.conversation,
    this.sentAt,
    super.key,
  });

  final List<MessageAttachment> attachments;

  /// A picture or a video was tapped.
  final ValueChanged<MessageAttachment> onOpenMedia;

  /// The kind of conversation of the message and when it was sent.
  final ConversationKind? conversation;
  final DateTime? sentAt;

  AttachmentOnScreen? _onScreen(MessageAttachment attachment) {
    final conversation = this.conversation;
    final sentAt = this.sentAt;
    if (conversation == null || sentAt == null) return null;
    return AttachmentOnScreen(attachment: attachment, conversation: conversation, sentAt: sentAt);
  }

  @override
  Widget build(BuildContext context) {
    final media = [
      for (final attachment in attachments)
        if (_isMedia(attachment.kind)) attachment,
    ];
    final rest = [
      for (final attachment in attachments)
        if (!_isMedia(attachment.kind)) attachment,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (media.isNotEmpty)
          AttachmentAlbum(
            ratios: [for (final attachment in media) attachment.aspectRatio],
            tileBuilder: (context, index) => AttachmentOnScreenMark(
              key: ValueKey(media[index].id),
              entry: _onScreen(media[index]),
              child: AttachmentTile(attachment: media[index], onOpen: onOpenMedia),
            ),
          ),
        for (final attachment in rest)
          AttachmentOnScreenMark(
            key: ValueKey(attachment.id),
            entry: _onScreen(attachment),
            child: MessageAttachmentFile(attachment: attachment),
          ),
      ],
    );
  }
}

/// A file of a stored message that is not a picture or a video, drawn by its
/// kind: a contact as its card, a voice message and an audio file as their
/// players, anything else as a row. The same in a bubble and in the list of a
/// conversation's files.
class MessageAttachmentFile extends StatelessWidget {
  const MessageAttachmentFile({required this.attachment, super.key});

  final MessageAttachment attachment;

  @override
  Widget build(BuildContext context) {
    return switch (attachment.kind) {
      AttachmentKind.contact => ContactAttachmentCard(attachment: attachment),
      // What is not ready is not played: the row says what it waits for.
      AttachmentKind.voice when attachment.status == AttachmentStatus.ready => VoiceAttachmentView(
        attachment: attachment,
      ),
      AttachmentKind.audio when attachment.status == AttachmentStatus.ready => AudioAttachmentRow(
        attachment: attachment,
      ),
      _ => AttachmentRow(attachment: attachment),
    };
  }
}

/// The files of a message still being sent in its bubble, laid out as those
/// of a stored one, each with how far it has come.
class OutboxAttachmentsView extends StatelessWidget {
  const OutboxAttachmentsView({required this.files, super.key});

  final List<OutboxAttachment> files;

  @override
  Widget build(BuildContext context) {
    final media = [
      for (final file in files)
        if (_isMedia(file.kind)) file,
    ];
    final rest = [
      for (final file in files)
        if (!_isMedia(file.kind)) file,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (media.isNotEmpty)
          AttachmentAlbum(
            ratios: [for (final file in media) file.aspectRatio],
            tileBuilder: (context, index) => OutboxAttachmentTile(key: ValueKey(media[index].id), file: media[index]),
          ),
        for (final file in rest) OutboxAttachmentRow(key: ValueKey(file.id), file: file),
      ],
    );
  }
}
