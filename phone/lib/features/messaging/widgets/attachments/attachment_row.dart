import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_actions.dart';
import 'package:webtrit_phone/features/settings/features/cache_management/utils/cache_usage_formatter.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'attachment_kind_view.dart';
import 'attachment_tile.dart';

/// The width of what a bubble shows of its files: the album, and a row. Where
/// a row stands outside a bubble - the list of a conversation's files - it
/// is the width an [AttachmentsWidthScope] above it gives.
double attachmentsWidthOf(BuildContext context) {
  final scoped = AttachmentsWidthScope.maybeOf(context);
  if (scoped != null) return scoped;
  // What a bubble may take of the screen, less its own padding.
  final room = MediaQuery.sizeOf(context).width - 96;
  return room < 280 ? room : 280;
}

/// Gives the rows of files below it a [width] of their own in place of a
/// bubble's.
class AttachmentsWidthScope extends InheritedWidget {
  const AttachmentsWidthScope({required this.width, required super.child, super.key});

  final double width;

  static double? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AttachmentsWidthScope>()?.width;

  @override
  bool updateShouldNotify(AttachmentsWidthScope oldWidget) => width != oldWidget.width;
}

/// The side of the round mark a row starts with, the same as the play
/// control of a sound ([PlaybackButton]), so the marks of one bubble line up
/// and the text of every row starts at one inset. Its colours are that
/// button's too - filled with the primary colour, the icon in the colour
/// that reads on it - so a file, a sound, a voice message and a contact are
/// one family, on an incoming and an outgoing bubble, light and dark.
const double kAttachmentMarkSide = 40;

/// The frame every row of a file shares: a round mark, a name and a line
/// under it.
class AttachmentRowFrame extends StatelessWidget {
  const AttachmentRowFrame({required this.leading, required this.title, this.subtitle, this.failed = false, super.key});

  final Widget leading;
  final String title;
  final String? subtitle;

  /// Drawn in the error colour.
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final subtitle = this.subtitle;

    return ConstrainedBox(
      // As tall as a touch target at least, and taller under a large font.
      constraints: BoxConstraints.tightFor(width: attachmentsWidthOf(context))
          .copyWith(minHeight: kMinInteractiveDimension),
      child: Row(
        children: [
          SizedBox.square(
            dimension: kAttachmentMarkSide,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: failed ? colorScheme.errorContainer : colorScheme.primary,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(color: failed ? colorScheme.onErrorContainer : colorScheme.onPrimary, size: 24),
                  child: leading,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                if (subtitle != null)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: failed ? colorScheme.error : null),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A file of a stored message that is shown as a row: a document or a file,
/// by its name and size. A tap downloads it, with the progress on its mark,
/// and opens it in the app the system gives its type to. An attachment that
/// is not ready says so and does nothing.
class AttachmentRow extends StatefulWidget {
  const AttachmentRow({required this.attachment, super.key});

  final MessageAttachment attachment;

  @override
  State<AttachmentRow> createState() => _AttachmentRowState();
}

class _AttachmentRowState extends State<AttachmentRow> {
  late final _cache = context.read<AttachmentsRepository>();
  late final _actions = context.read<AttachmentActions>();

  bool _fetching = false;

  /// What the last tap ended in, said under the name until the next one.
  String? _failure;

  Future<void> _open() async {
    if (_fetching) return;
    final l10n = context.l10n;
    final attachment = widget.attachment;
    setState(() {
      _fetching = true;
      _failure = null;
    });

    String? failure;
    try {
      final file = await _cache.fetchFile(attachment.id);
      if (!await _actions.open(file, attachment)) failure = l10n.messaging_Attachment_noAppToOpen;
    } catch (_) {
      failure = l10n.messaging_Attachment_downloadFailed;
    }
    if (mounted) {
      setState(() {
        _fetching = false;
        _failure = failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final attachment = widget.attachment;
    final kind = attachment.kind;
    final size = attachment.size;
    final name = attachment.fileName ?? kind.label(l10n);

    final unavailable = switch (attachment.status) {
      AttachmentStatus.ready || AttachmentStatus.processing || AttachmentStatus.processingFailed => null,
      AttachmentStatus.importing => l10n.messaging_Attachment_importing,
      AttachmentStatus.importFailed => l10n.messaging_Attachment_importFailed,
      AttachmentStatus.unknown => l10n.messaging_SemanticsLabel_attachmentUnavailable,
    };
    if (unavailable != null) {
      return Semantics(
        identifier: messageAttachmentRowId,
        child: AttachmentRowFrame(
          leading: Icon(
            attachment.status == AttachmentStatus.importFailed ? Icons.error_outline : Icons.hourglass_empty,
          ),
          title: unavailable,
        ),
      );
    }

    return SemanticAction.button(
      label: l10n.messaging_SemanticsLabel_attachmentOpen(name),
      identifier: messageAttachmentRowId,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _open,
        // The name of the button holds the name of the file already.
        child: ExcludeSemantics(
          child: AttachmentRowFrame(
            failed: _failure != null,
            leading: _fetching
                ? ValueListenableBuilder<double?>(
                    valueListenable: _cache.progressOf(attachment.id),
                    builder: (context, progress, _) => SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  )
                : Icon(kind.icon),
            title: name,
            subtitle: _failure ?? (size != null ? formatBytes(size, l10n) : null),
          ),
        ),
      ),
    );
  }
}

/// A file of a message still being sent that is shown as a row, with the
/// step that runs on it on its mark; one that failed for good is drawn in
/// the error colour, so the user sees which one holds the message.
class OutboxAttachmentRow extends StatelessWidget {
  const OutboxAttachmentRow({required this.file, super.key});

  final OutboxAttachment file;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;
    final size = file.size;
    final durationMs = file.durationMs;
    final kindLabel = file.kind.label(l10n);

    return Semantics(
      label: file.isFailed
          ? l10n.messaging_SemanticsLabel_attachmentFailed(kindLabel)
          : l10n.messaging_SemanticsLabel_attachmentSending(kindLabel),
      identifier: messageOutboxAttachmentRowId,
      child: AttachmentRowFrame(
        failed: file.isFailed,
        leading: file.isFailed
            ? const Icon(Icons.error_outline)
            : file.isUploaded
            ? Icon(file.kind.icon)
            : AttachmentStageRing(
                stage: file.stage,
                progress: file.progress,
                dimension: 32,
                color: colorScheme.onPrimary,
              ),
        // A voice message has no name worth showing: it is told by its kind
        // and its length.
        title: file.kind == AttachmentKind.voice ? kindLabel : file.fileName ?? kindLabel,
        subtitle: file.isFailed
            ? l10n.messaging_Attachment_notSent
            : durationMs != null
            ? formatAttachmentDuration(durationMs)
            : size != null
            ? formatBytes(size, l10n)
            : null,
      ),
    );
  }
}
