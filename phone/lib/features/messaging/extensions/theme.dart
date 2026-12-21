import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/models/models.dart';

extension MsgViewExt on ThemeData {
  TextStyle get userNameStyle => TextStyle(color: colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w600);

  TextStyle get contentStyle => TextStyle(color: colorScheme.onSurface, fontSize: 14);

  TextStyle get subContentStyle => TextStyle(color: colorScheme.onSurface.withValues(alpha: 0.5), fontSize: 10);

  Color get contentColor => colorScheme.onPrimaryFixed;

  /// What is drawn over a picture or a video does not follow the theme's
  /// light or dark: the picture under it is the same in both. One pair for
  /// the play mark, the length of a video, the ring of a file on its way and
  /// the controls of the viewer.
  Color get overMediaScrim => const Color(0x8C000000);

  Color get overMediaContent => const Color(0xFFFFFFFF);

  /// The page of the viewer, black in both themes.
  Color get viewerBackground => const Color(0xFF000000);

  /// The colour of a part of the cache of attachments on its chart. Not the
  /// brand's: the parts have to be told from one another by anyone, colour
  /// blind readers included, whatever the brand's colours are. So it is a set
  /// checked for that, with steps of its own for a light and for a dark
  /// surface, and a part keeps its colour whatever the others weigh. The last
  /// part, what is left over, is a neutral.
  Color attachmentsCachePartColor(AttachmentsCachePart part) {
    final dark = brightness == Brightness.dark;
    return switch (part) {
      AttachmentsCachePart.videos => Color(dark ? 0xFF338CED : 0xFF257DE0),
      AttachmentsCachePart.photos => Color(dark ? 0xFFE76624 : 0xFFF47230),
      AttachmentsCachePart.audio => Color(dark ? 0xFF00A888 : 0xFF00B894),
      AttachmentsCachePart.files => Color(dark ? 0xFFD28E05 : 0xFFF2A600),
      AttachmentsCachePart.partlyDownloaded => Color(dark ? 0xFFE24D8B : 0xFFEE7FAC),
      AttachmentsCachePart.other => colorScheme.outline,
    };
  }

  BoxDecoration messageDecoration(bool isMine, bool isViewedByUser) {
    return BoxDecoration(
      color: isMine
          ? colorScheme.primaryFixed.withValues(alpha: 0.3)
          : colorScheme.tertiaryFixed.withValues(alpha: isViewedByUser ? 0.3 : 0.15),
      borderRadius: isMine
          ? const BorderRadius.only(
              topLeft: Radius.circular(12),
              topRight: Radius.circular(12),
              bottomLeft: Radius.circular(12),
            )
          : const BorderRadius.only(
              topLeft: Radius.circular(12),
              topRight: Radius.circular(12),
              bottomRight: Radius.circular(12),
            ),
    );
  }

  BoxDecoration roundQuoteDecoration(bool isMine) {
    return BoxDecoration(
      color: isMine
          ? colorScheme.primaryFixed.withValues(alpha: 0.5)
          : colorScheme.tertiaryFixed.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(8),
      border: Border(left: BorderSide(color: colorScheme.primaryFixed, width: 2)),
    );
  }

  BoxDecoration strongQuoteDecoration(bool isMine) {
    return BoxDecoration(
      color: isMine
          ? colorScheme.primaryFixed.withValues(alpha: 0.5)
          : colorScheme.tertiaryFixed.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(0),
      border: Border(left: BorderSide(color: colorScheme.primaryFixed, width: 2)),
    );
  }
}
