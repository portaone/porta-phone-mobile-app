import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_tile.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// The thumbnail of the first picture or video of [attachments] - the last
/// message of a conversation - small and square before the text of its row,
/// as messengers show it; nothing while there is none on the device. It is
/// decoration: the row says what the message is in words.
///
/// It asks for nothing: the row on screen ([ConversationOnScreenMark]) has
/// the last messages of its conversation fetched ahead, and the thumbnail is
/// shown once it comes.
///
/// Its place is kept from the first build, an empty square until the
/// thumbnail comes, and it is as tall as a line of the preview in
/// [textStyle]: a thumbnail that arrives while the user reads moves neither
/// the text beside it nor the row.
class ConversationPreviewThumbnail extends StatefulWidget {
  const ConversationPreviewThumbnail({required this.attachments, this.textStyle, super.key});

  final List<MessageAttachment> attachments;

  /// The style of the text of the preview beside it, whose line it matches.
  final TextStyle? textStyle;

  @override
  State<ConversationPreviewThumbnail> createState() => _ConversationPreviewThumbnailState();
}

class _ConversationPreviewThumbnailState extends State<ConversationPreviewThumbnail> {
  late final AttachmentsRepository? _attachmentsRepository = context.read<AttachmentsRepository?>();
  File? _thumbnail;
  StreamSubscription<String>? _coming;

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(ConversationPreviewThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachments != widget.attachments) _look();
  }

  @override
  void dispose() {
    _coming?.cancel();
    super.dispose();
  }

  String? get _mediaId {
    for (final attachment in widget.attachments) {
      final media = attachment.kind == AttachmentKind.image || attachment.kind == AttachmentKind.video;
      if (media && attachment.status == AttachmentStatus.ready) return attachment.id;
    }
    return null;
  }

  void _look() {
    _coming?.cancel();
    _coming = null;
    final attachmentsRepository = _attachmentsRepository;
    final id = _mediaId;
    _thumbnail = id == null ? null : attachmentsRepository?.thumbnail(id);
    if (attachmentsRepository == null || id == null || _thumbnail != null) return;
    _coming = attachmentsRepository.thumbnails.where((made) => made == id).listen((_) {
      if (!mounted || _mediaId != id) return;
      setState(() => _thumbnail = attachmentsRepository.thumbnail(id));
    });
  }

  /// The height of one line of the preview, as the text beside it lays out.
  double _lineHeight(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: DefaultTextStyle.of(context).style.merge(widget.textStyle)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    // Nothing to wait for: no place is kept.
    if (_attachmentsRepository == null || _mediaId == null) return const SizedBox.shrink();
    final thumbnail = _thumbnail;
    final side = _lineHeight(context);
    final empty = ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox.square(
          dimension: side,
          child: thumbnail == null
              ? empty
              : Image(
                  image: AttachmentTile.thumbnailImage(thumbnail),
                  width: side,
                  height: side,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (context, error, stack) => empty,
                ),
        ),
      ),
    );
  }
}
