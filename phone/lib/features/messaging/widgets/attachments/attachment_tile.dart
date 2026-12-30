import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/extensions/theme.dart';
import 'package:webtrit_phone/features/messaging/models/animated_picture.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_preparer.dart';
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
/// The thumbnail is always read from the cache by one path: the core's own,
/// fetched, or for one that came with none - the pictures of an incoming
/// MMS - one made on the device ([AttachmentsRepository.ownThumbnail]): of a
/// picture once its file is here, fetched ahead or opened, of a video from a
/// frame cut from the head of its file. A tile on screen asks at once for
/// what costs little - the core's thumbnail, a thumbnail of a picture whose
/// file is here - whatever waits to be fetched ahead. The thumbnail of a
/// video that came with none costs a megabyte of its file: the tile waits
/// for it to be made ([AttachmentsRepository.thumbnails]), which what is
/// fetched ahead does once the tile has stayed on screen.
///
/// A thumbnail is a small picture ([AttachmentPreparer.thumbnailSide]), and
/// a tile drawn much larger than it - a picture alone in its message, over
/// the whole width of the bubble - shows its blur and the blocks of its
/// compression. Such a tile draws the picture's own file in the thumbnail's
/// place once that file is on the device, decoded at the size of the tile.
/// The tile asks for no file: it draws one that is here, and learns of one
/// that comes ([AttachmentsRepository.fetched]).
///
/// A picture that may move ([AnimatedPicture]: a GIF, a WebP) is drawn from
/// its file at any size of the tile, and then plays. While the tile of a GIF
/// is still - the file is not here, or the system asks for no animations - a
/// mark says that it is one; a WebP has none, since its type does not tell
/// whether it moves.
class AttachmentTile extends StatefulWidget {
  const AttachmentTile({required this.attachment, required this.onOpen, this.drawsFile = true, super.key});

  final MessageAttachment attachment;
  final ValueChanged<MessageAttachment> onOpen;

  /// Whether the tile may draw the picture's own file in the thumbnail's
  /// place. Not where many small tiles stand together - the grid of a
  /// conversation's media - which stay on still thumbnails whatever the
  /// screen.
  final bool drawsFile;

  /// How many times longer than its thumbnail a tile is drawn, in the pixels
  /// of the screen, before the file is drawn in the thumbnail's place: under
  /// it the thumbnail is as good to the eye, and decoding a file for every
  /// tile of an album or of a grid buys nothing.
  static const wholeFileFrom = 1.5;

  /// The most pixels a side a thumbnail is decoded at. A bound against a
  /// thumbnail made to harm, not the size of one: well over what the app
  /// makes ([AttachmentPreparer.thumbnailSide]), so that size can grow, and a
  /// thumbnail at the bound is still four megabytes decoded, not hundreds.
  ///
  /// It stands in for a check nobody makes yet: the core takes a thumbnail
  /// as the sending client made it, trusting the client, and holds it only
  /// to its weight. Once the core converts media itself, the thumbnail is
  /// its own, and what it is in pixels is the core's to say.
  static const thumbnailDecodeSide = 1024;

  /// The thumbnail [file] of an attachment, as it is drawn anywhere: decoded
  /// within [thumbnailDecodeSide] a side, never enlarged.
  ///
  /// A thumbnail is the sender's: the core holds it only to its weight, and
  /// a JPEG of a few kilobytes can be thousands of pixels a side, tens of
  /// megabytes once decoded whole - for every tile of an album, and again in
  /// the list of conversations at the next start.
  static ImageProvider thumbnailImage(File file) {
    return ResizeImage(
      FileImage(file),
      width: thumbnailDecodeSide,
      height: thumbnailDecodeSide,
      policy: ResizeImagePolicy.fit,
    );
  }

  @override
  State<AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<AttachmentTile> {
  late final AttachmentsRepository _attachmentsRepository = context.read<AttachmentsRepository>();
  File? _thumbnail;

  /// Waits for the file of a picture with no thumbnail to come, to make one of it.
  StreamSubscription<String>? _fetched;

  /// Waits for the thumbnail of a video with none to be made for it.
  StreamSubscription<String>? _made;

  /// The blur drawn until the thumbnail is in, made once of the preview the
  /// message carries.
  ImageProvider? _preview;
  String? _previewOf;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  @override
  void dispose() {
    _made?.cancel();
    _fetched?.cancel();
    super.dispose();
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
    if (oldWidget.attachment.id != widget.attachment.id) {
      _fetched?.cancel();
      _fetched = null;
      _made?.cancel();
      _made = null;
      _thumbnail = null;
    }
    // A message update may bring the thumbnail or make the attachment ready.
    if (oldWidget.attachment != widget.attachment && _thumbnail == null) _loadThumbnail();
  }

  bool get _ready => widget.attachment.status == AttachmentStatus.ready;

  /// Whether the picture may move, by the type the core says: it is then
  /// drawn from its file at any size, which plays it.
  bool get _mayMove =>
      widget.attachment.kind == AttachmentKind.image && AnimatedPicture.mayMove(widget.attachment.contentType);

  /// Whether the picture is known to move before its file is here: a GIF.
  /// A WebP may as well be a still picture, and its type does not tell.
  bool get _isGif => _mayMove && widget.attachment.contentType?.toLowerCase() == AnimatedPicture.gif;

  /// The longest side, in pixels, the file is decoded at for a tile of the
  /// size [tile]. Null where the thumbnail is what the tile draws: unless
  /// [atAnySize], where the tile is not that much larger than the thumbnail.
  int? _wholeFileSide(Size tile, double pixelRatio, {required bool atAnySize}) {
    if (!tile.isFinite || tile.isEmpty) return null;
    final attachment = widget.attachment;
    final drawn = tile.longestSide * pixelRatio;

    if (!atAnySize) {
      // The size the core says; one made on this device is made at the same.
      final said = math.max(attachment.thumbnailWidth ?? 0, attachment.thumbnailHeight ?? 0);
      final thumbnailSide = said > 0 ? said : AttachmentPreparer.thumbnailSide;
      if (drawn <= thumbnailSide * AttachmentTile.wholeFileFrom) return null;
    }

    // The picture covers the tile, so one of other proportions is drawn
    // larger than the tile and cut. A strip or a panorama would then ask for
    // nearly all of itself: no more than twice the tile is decoded.
    final ratio = attachment.aspectRatio ?? tile.aspectRatio;
    final width = math.max(tile.width, tile.height * ratio);
    final covering = math.max(width, width / ratio) * pixelRatio;
    return math.min(covering, drawn * 2).ceil();
  }

  Future<void> _loadThumbnail() async {
    final attachment = widget.attachment;
    if (!_ready) return;

    final cached = _attachmentsRepository.thumbnail(attachment.id);
    if (cached != null) {
      _thumbnail = cached;
      return;
    }
    if (!attachment.hasThumbnail && attachment.kind == AttachmentKind.video) {
      // The thumbnail of a video that came with none costs the head of its
      // file, a megabyte of it. A tile does not ask for that itself: a scroll
      // builds every tile it passes, and each would start its fetch. What is
      // fetched ahead does it once the tile has stayed on screen, and the
      // tile shows the thumbnail when it is there.
      _made ??= _attachmentsRepository.thumbnails.where((id) => id == attachment.id).listen(_onFetched);
      return;
    }
    try {
      final loaded = attachment.hasThumbnail
          ? await _attachmentsRepository.fetchThumbnail(attachment.id)
          : await _ownThumbnail(attachment);
      if (loaded != null && mounted) setState(() => _thumbnail = loaded);
    } catch (_) {
      // The placeholder stays; the tile asks again when it is built anew.
    }
  }

  Future<File?> _ownThumbnail(MessageAttachment attachment) async {
    final made = await _attachmentsRepository.ownThumbnail(attachment.id, attachment.kind);
    if (made == null && attachment.kind == AttachmentKind.image && _fetched == null && mounted) {
      // Its file is not here: the thumbnail is made once it comes, fetched
      // ahead or opened by the user.
      _fetched = _attachmentsRepository.fetched.where((id) => id == attachment.id).listen(_onFetched);
    }
    return made;
  }

  void _onFetched(String _) {
    if (_thumbnail != null) return;
    // Told after the build: a thumbnail that is on the device by now is
    // shown at once, where a first build would only take it.
    final made = _attachmentsRepository.thumbnail(widget.attachment.id);
    if (made != null) {
      setState(() => _thumbnail = made);
      return;
    }
    _loadThumbnail();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;
    final attachment = widget.attachment;
    final thumbnail = _thumbnail;
    final preview = _ready && thumbnail == null ? _previewImage : null;
    final durationMs = attachment.durationMs;

    final plain = ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      // Not ready, or a status this build does not know: nothing to act on.
      child: Icon(_ready ? attachment.kind.icon : Icons.hourglass_empty),
    );
    final Widget still;
    if (thumbnail != null) {
      still = Image(
        image: AttachmentTile.thumbnailImage(thumbnail),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        // A thumbnail that does not decode leaves the plain tile.
        errorBuilder: (context, error, stack) => plain,
      );
    } else if (preview != null) {
      // A preview is a decoration made of what the sender put in the message:
      // one that does not decode leaves the plain tile, never an error.
      still = Image(
        image: preview,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stack) => plain,
      );
    } else {
      still = plain;
    }

    final isGif = _isGif;
    final drawsFile = widget.drawsFile && _ready && attachment.kind == AttachmentKind.image;
    // The platform's own wish for no motion: the picture widget then stops
    // an animation at its first frame by itself, so the file is drawn only
    // where it would be for a picture that does not move.
    final plays = _mayMove && !MediaQuery.disableAnimationsOf(context);
    final gifMark = drawsFile && isGif
        ? Align(
            alignment: Alignment.bottomLeft,
            child: AttachmentTileChip(text: l10n.messaging_Attachment_gif),
          )
        : null;
    // What the tile draws without the file.
    final withoutFile = gifMark == null ? still : Stack(fit: StackFit.expand, children: [still, gifMark]);

    final tile = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (drawsFile)
            LayoutBuilder(
              builder: (context, constraints) {
                final side = _wholeFileSide(
                  constraints.biggest,
                  MediaQuery.devicePixelRatioOf(context),
                  atAnySize: plays,
                );
                if (side == null) return withoutFile;
                return _WholePicture(
                  attachmentId: attachment.id,
                  side: side,
                  placeholder: withoutFile,
                  // A still frame of an animation keeps its mark.
                  mark: plays ? null : gifMark,
                );
              },
            )
          else
            still,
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
      label: isGif ? l10n.messaging_Attachment_gif : attachment.kind.label(l10n),
      identifier: messageAttachmentTileId,
      // The name says what it is; the length drawn on a video and the mark
      // of an animation are not a second thing to read.
      child: GestureDetector(
        onTap: () => widget.onOpen(attachment),
        child: ExcludeSemantics(child: tile),
      ),
    );
  }
}

/// The file of the picture [attachmentId] in the place of what its tile
/// draws without it ([placeholder]), once that file is on the device: the
/// placeholder until then, and where the platform cannot read the file. The
/// file comes in over the placeholder when its first frame is decoded, and
/// the placeholder goes only then: the tile is never empty, and nothing of
/// the thumbnail is left to show through a picture that is not opaque.
class _WholePicture extends StatefulWidget {
  const _WholePicture({required this.attachmentId, required this.side, required this.placeholder, this.mark});

  final String attachmentId;

  /// The longest side the file is decoded at, in pixels.
  final int side;

  final Widget placeholder;

  /// Drawn over the file too, where it says what the file does not show.
  final Widget? mark;

  @override
  State<_WholePicture> createState() => _WholePictureState();
}

class _WholePictureState extends State<_WholePicture> {
  late final AttachmentsRepository _attachmentsRepository = context.read<AttachmentsRepository>();
  File? _file;

  /// Waits for the file to come, fetched ahead or opened by the user.
  StreamSubscription<String>? _fetched;

  // Tell the two apart for the switch between them. The placeholder is
  // built anew where the arrival of the file moves it under the picture of
  // the file; its thumbnail is decoded already and is drawn in the same frame.
  static const _placeholderKey = ValueKey('placeholder');
  static const _fileKey = ValueKey('file');

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(_WholePicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachmentId != widget.attachmentId) {
      _fetched?.cancel();
      _fetched = null;
      _file = null;
      _find();
    }
  }

  @override
  void dispose() {
    _fetched?.cancel();
    super.dispose();
  }

  void _find() {
    final id = widget.attachmentId;
    _file = _attachmentsRepository.file(id);
    if (_file == null) _fetched = _attachmentsRepository.fetched.where((fetched) => fetched == id).listen(_onFetched);
  }

  void _onFetched(String _) {
    final file = _attachmentsRepository.file(widget.attachmentId);
    if (file != null) setState(() => _file = file);
  }

  Widget get _placeholder => KeyedSubtree(key: _placeholderKey, child: widget.placeholder);

  /// The placeholder until the first frame of the file, then the file,
  /// brought in over it; a file decoded before is there from the start.
  Widget _appear(BuildContext context, Widget child, int? frame, bool wasSynchronouslyLoaded) {
    final mark = widget.mark;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      layoutBuilder: _fill,
      transitionBuilder: _fadeFileIn,
      child: frame == null
          ? _placeholder
          : KeyedSubtree(
              key: _fileKey,
              child: mark == null ? child : Stack(fit: StackFit.expand, children: [child, mark]),
            ),
    );
  }

  static Widget _fill(Widget? current, List<Widget> previous) =>
      Stack(fit: StackFit.expand, children: [...previous, ?current]);

  /// The file fades in; the placeholder under it stays whole until the file
  /// is, so the two never let the bubble show through between them.
  static Widget _fadeFileIn(Widget child, Animation<double> animation) =>
      child.key == _fileKey ? FadeTransition(opacity: animation, child: child) : child;

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null) return _placeholder;

    return Image(
      // Decoded near the size it is shown: a photo of a phone is tens of
      // megabytes decoded whole, and a conversation shows many.
      image: ResizeImage(FileImage(file), width: widget.side, height: widget.side, policy: ResizeImagePolicy.fit),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      frameBuilder: _appear,
      // A format the platform does not read: the thumbnail stays.
      errorBuilder: (context, error, stack) => _placeholder,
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
  Widget build(BuildContext context) => AttachmentTileChip(text: formatAttachmentDuration(durationMs));
}

/// A word or a figure in a corner of a tile, over its picture: the length of
/// a video, the mark of an animation.
class AttachmentTileChip extends StatelessWidget {
  const AttachmentTileChip({required this.text, super.key});

  final String text;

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
            text,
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
/// album. A ring says the stage that runs on it and how far that stage is,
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
    final attachmentsOutboxRepository = context.read<AttachmentsOutboxRepository>();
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
                attachmentsOutboxRepository.file(path),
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

/// The ring of the stage that runs on a file: one pass while the file is
/// prepared, with nothing in its centre, another while it is uploaded, with an
/// arrow up. The row is written seldom, so the ring moves between two writes by
/// itself.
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
      // The ring alone: an icon of the work done on the file reads as a control.
      OutboxAttachmentStage.preparing => null,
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
                // A stage that cannot say how far it is turns without an end.
                value: progress == null ? null : value,
                strokeWidth: 3,
                color: color,
                backgroundColor: color.withValues(alpha: 0.3),
              ),
            ),
          if (icon != null) Icon(icon, color: color, size: dimension * 0.45),
        ],
      ),
    );
  }
}
