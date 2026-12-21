import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/features/messaging/extensions/theme.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

/// What takes the space of the cache of attachments: one thin bar split in
/// proportion to the parts, and under it each part by name with its size.
///
/// The bar carries no text - the list beside it gives every figure - and is
/// hidden from a screen reader for the same reason: the rows say it in words.
/// A part that takes nothing is drawn nowhere.
class AttachmentsCacheUsageChart extends StatelessWidget {
  const AttachmentsCacheUsageChart({required this.usage, super.key});

  final AttachmentsCacheUsage usage;

  @override
  Widget build(BuildContext context) {
    final parts = usage.parts;
    if (parts.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: _UsageBar(usage: usage)),
        const SizedBox(height: 12),
        for (final part in parts) _UsageRow(part: part, bytes: usage.of(part)),
      ],
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({required this.usage});

  final AttachmentsCacheUsage usage;

  static const double _height = 8;

  /// The surface shown between two parts, so that neighbours are told apart
  /// by more than their colours.
  static const double _gap = 2;

  /// The least share of the bar a part is drawn with, in thousandths: a part
  /// of a few kilobytes beside hundreds of megabytes would else be no wider
  /// than nothing, and its row in the list would have no mark on the bar.
  static const int _leastShare = 12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = usage.total;

    return ClipRRect(
      borderRadius: BorderRadius.circular(_height / 2),
      child: SizedBox(
        height: _height,
        child: Row(
          // A part has no child to take its height from: it fills the bar's.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: _gap,
          children: [
            for (final part in usage.parts)
              Expanded(
                flex: (usage.of(part) * 1000 ~/ total).clamp(_leastShare, 1000),
                child: ColoredBox(color: theme.attachmentsCachePartColor(part)),
              ),
          ],
        ),
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({required this.part, required this.bytes});

  final AttachmentsCachePart part;
  final int bytes;

  static String _nameOf(AppLocalizations l10n, AttachmentsCachePart part) => switch (part) {
    AttachmentsCachePart.videos => l10n.attachmentsSettings_CachePart_videos,
    AttachmentsCachePart.photos => l10n.attachmentsSettings_CachePart_photos,
    AttachmentsCachePart.audio => l10n.attachmentsSettings_CachePart_audio,
    AttachmentsCachePart.files => l10n.attachmentsSettings_CachePart_files,
    AttachmentsCachePart.partlyDownloaded => l10n.attachmentsSettings_CachePart_partlyDownloaded,
    AttachmentsCachePart.other => l10n.attachmentsSettings_CachePart_other,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // The name and the size wear the colours of text; the dot alone carries
    // the colour of the part.
    final nameStyle = theme.textTheme.bodyMedium;
    final sizeStyle = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: theme.attachmentsCachePartColor(part), shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 10),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(_nameOf(l10n, part), style: nameStyle)),
            const SizedBox(width: 12),
            Text(formatBytes(bytes, l10n), style: sizeStyle),
          ],
        ),
      ),
    );
  }
}
