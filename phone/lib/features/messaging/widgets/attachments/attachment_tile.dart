import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/extensions/theme.dart';
import 'package:webtrit_phone/features/messaging/utils/thumbhash.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'attachment_kind_view.dart';

/// A picture or a video of a stored message, as a tile of the album: its
/// thumbnail, for a video with the play mark and its length, and a tap opens
/// it. It fills the place the album gives it. An attachment that is not
/// ready is a placeholder with nothing to act on.
///
/// A picture that came with no thumbnail is drawn from its own file while
/// that is small ([MessageAttachment.showsOwnFileInTile]): the pictures of an
/// incoming MMS would otherwise all be placeholders until opened.
class AttachmentTile extends StatefulWidget {
  const AttachmentTile({required this.attachment, required this.onOpen, super.key});

  final MessageAttachment attachment;
  final ValueChanged<MessageAttachment> onOpen;

  @override
  State<AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<AttachmentTile> {
  late final AttachmentsRepository _cache = context.read<AttachmentsRepository>();
  File? _thumbnail;

  /// The picture's own file, drawn in place of the thumbnail it has none of.
  File? _ownFile;

  /// The blur drawn until the thumbnail is in, made once of the preview the
  /// message carries.
  ImageProvider? _preview;
  String? _previewOf;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  ImageProvider? get _previewImage {
    final preview = widget.attachment.preview;
    if (preview != _previewOf) {
      _previewOf = preview;
      _preview = AttachmentPreview.imageOf(preview);
    }
    return _preview;
  }

  @override
  void didUpdateWidget(AttachmentTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A message update may bring the thumbnail or make the attachment ready.
    if (oldWidget.attachment != widget.attachment && _thumbnail == null && _ownFile == null) _loadThumbnail();
  }

  bool get _ready => widget.attachment.status == AttachmentStatus.ready;

  Future<void> _loadThumbnail() async {
    final attachment = widget.attachment;
    if (attachment.showsOwnFileInTile) return _loadOwnFile(attachment);
    if (!_ready || !attachment.hasThumbnail) return;

    final cached = _cache.thumbnail(attachment.id);
    if (cached != null) {
      _thumbnail = cached;
      return;
    }
    try {
      final fetched = await _cache.fetchThumbnail(attachment.id);
      if (mounted) setState(() => _thumbnail = fetched);
    } catch (_) {
      // The placeholder stays; the tile asks again when it is built anew.
    }
  }

  Future<void> _loadOwnFile(MessageAttachment attachment) async {
    final cached = _cache.file(attachment.id);
    if (cached != null) {
      _ownFile = cached;
      return;
    }
    try {
      final fetched = await _cache.fetchFile(attachment.id);
      if (mounted) setState(() => _ownFile = fetched);
    } catch (_) {
      // The placeholder stays; the tile asks again when it is built anew.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;
    final attachment = widget.attachment;
    final thumbnail = _thumbnail;
    final ownFile = _ownFile;
    final preview = _ready && thumbnail == null && ownFile == null ? _previewImage : null;
    final durationMs = attachment.durationMs;

    final tile = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (thumbnail != null)
            Image.file(thumbnail, fit: BoxFit.cover, excludeFromSemantics: true)
          else if (ownFile != null)
            _OwnFilePicture(file: ownFile, placeholder: Icon(attachment.kind.icon))
          else if (preview != null)
            Image(image: preview, fit: BoxFit.cover, excludeFromSemantics: true)
          else
            ColoredBox(
              color: colorScheme.surfaceContainerHighest,
              // Not ready, or a status this build does not know: nothing to act on.
              child: Icon(_ready ? attachment.kind.icon : Icons.hourglass_empty),
            ),
          if (_ready && attachment.kind == AttachmentKind.video) ...[
            const Center(child: AttachmentPlayMark()),
            if (durationMs != null)
              Align(
                alignment: Alignment.bottomLeft,
                child: AttachmentDurationChip(durationMs: durationMs),
              ),
          ],
        ],
      ),
    );

    if (!_ready) {
      return Semantics(
        label: l10n.messaging_SemanticsLabel_attachmentUnavailable,
        identifier: messageAttachmentTileId,
        child: ExcludeSemantics(child: tile),
      );
    }
    return SemanticAction.button(
      label: attachment.kind.label(l10n),
      identifier: messageAttachmentTileId,
      // The name says what it is; the length drawn on a video is not a
      // second thing to read.
      child: GestureDetector(
        onTap: () => widget.onOpen(attachment),
        child: ExcludeSemantics(child: tile),
      ),
    );
  }
}

/// A picture drawn in a tile from its own file: decoded at the size of the
/// tile, since a photo decoded whole is tens of megabytes of pixels.
class _OwnFilePicture extends StatelessWidget {
  const _OwnFilePicture({required this.file, required this.placeholder});

  final File file;
  final Widget placeholder;

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final background = Theme.of(context).colorScheme.surfaceContainerHighest;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Wide enough for the longer side of the tile whichever way the
        // picture lies; its proportions are kept.
        final side = constraints.biggest.longestSide;
        return Image.file(
          file,
          fit: BoxFit.cover,
          cacheWidth: side.isFinite && side > 0 ? (side * pixelRatio).round() : null,
          excludeFromSemantics: true,
          errorBuilder: (context, error, stack) => ColoredBox(color: background, child: placeholder),
        );
      },
    );
  }
}

/// The mark of something that plays, over its picture.
class AttachmentPlayMark extends StatelessWidget {
  const AttachmentPlayMark({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(color: theme.overMediaScrim, shape: BoxShape.circle),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(Icons.play_arrow, color: theme.overMediaContent, size: 28),
      ),
    );
  }
}

/// How long a video lasts, in a corner of its tile.
class AttachmentDurationChip extends StatelessWidget {
  const AttachmentDurationChip({required this.durationMs, super.key});

  final int durationMs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(4),
      child: DecoratedBox(
        decoration: BoxDecoration(color: theme.overMediaScrim, borderRadius: BorderRadius.circular(8)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            formatAttachmentDuration(durationMs),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.overMediaContent,
              // The figures of one width: the chip does not change its size
              // from one video to the next.
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// A picture or a video of a message still being sent, as a tile of the
/// album. A ring says the step that runs on it and how far that step is,
/// read from the file's row; a file that failed for good is marked in the
/// error colour, so the user sees which one holds the message.
class OutboxAttachmentTile extends StatelessWidget {
  const OutboxAttachmentTile({required this.file, super.key});

  final OutboxAttachment file;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final storage = context.read<AttachmentsOutboxRepository>();
    // A picture is shown from the app's copy until its thumbnail is made; a
    // video has no picture before that.
    final path = file.thumbnailPath ?? (file.kind == AttachmentKind.image ? file.sourcePath : null);
    // The icon of the kind stands where nothing else is drawn in the middle:
    // while a file is on its way the ring is there, and after a failure its mark.
    final plain = file.isUploaded && !file.isFailed;
    final placeholder = ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: plain ? Icon(file.kind.icon) : null,
    );

    return Semantics(
      label: file.isFailed
          ? l10n.messaging_SemanticsLabel_attachmentFailed(file.kind.label(l10n))
          : l10n.messaging_SemanticsLabel_attachmentSending(file.kind.label(l10n)),
      identifier: messageOutboxAttachmentTileId,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (path != null)
              Image.file(
                storage.file(path),
                fit: BoxFit.cover,
                // Decoded near the size it is shown: a photo of a phone is
                // tens of megabytes decoded whole.
                cacheWidth: (280 * MediaQuery.devicePixelRatioOf(context)).round(),
                excludeFromSemantics: true,
                errorBuilder: (context, error, stack) => placeholder,
              )
            else
              placeholder,
            // The picture stays in sight under either mark, dimmed.
            if (file.isFailed)
              ColoredBox(
                color: theme.overMediaScrim,
                child: Icon(Icons.error_outline, color: colorScheme.errorContainer, size: 32),
              )
            else if (!file.isUploaded)
              ColoredBox(
                color: theme.overMediaScrim,
                child: Center(
                  child: AttachmentStageRing(stage: file.stage, progress: file.progress),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The ring of the step that runs on a file, with the step's icon in its
/// centre: one pass while the file is prepared, another while it is uploaded.
/// The row is written seldom, so the ring moves between two writes by itself.
class AttachmentStageRing extends StatelessWidget {
  const AttachmentStageRing({required this.stage, required this.progress, this.dimension = 44, this.color, super.key});

  final OutboxAttachmentStage? stage;
  final double? progress;
  final double dimension;

  /// Of the ring and its icon; by default what reads over a picture.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? Theme.of(context).overMediaContent;
    final icon = switch (stage) {
      OutboxAttachmentStage.preparing => Icons.tune,
      OutboxAttachmentStage.uploading => Icons.arrow_upward,
      // Its turn has not come yet.
      null => Icons.schedule,
    };

    return SizedBox.square(
      dimension: dimension,
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          if (stage != null)
            TweenAnimationBuilder<double>(
              tween: Tween(end: progress ?? 0),
              duration: const Duration(milliseconds: 500),
              builder: (context, value, _) => CircularProgressIndicator(
                // A step that cannot say how far it is turns without an end.
                value: progress == null ? null : value,
                strokeWidth: 3,
                color: color,
                backgroundColor: color.withValues(alpha: 0.3),
              ),
            ),
          Icon(icon, color: color, size: dimension * 0.45),
        ],
      ),
    );
  }
}
