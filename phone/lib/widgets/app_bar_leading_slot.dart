import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/theme.dart';

/// The brand's picture in the app bar's leading corner, drawn from [style].
///
/// It is the bar's leading widget rather than a part of the title row: only
/// the leading slot reaches the bar's edge, so only there can a plate fill the
/// corner; the title row starts a title spacing in from it.
class AppBarLeadingSlot extends StatelessWidget {
  const AppBarLeadingSlot({super.key, required this.style, required this.barHeight, required this.barWidth});

  final AppBarLeadingStyle style;

  /// The height of the toolbar the slot sits in.
  final double barHeight;

  /// The width of the bar, which caps the slot's.
  final double barWidth;

  /// The most of the bar's width the slot may take, so the session status,
  /// the title and the bar's own controls keep room on a narrow screen.
  static const maxWidthFraction = 0.5;

  /// The width the bar gives its leading slot for [style].
  static double widthFor(AppBarLeadingStyle style, {required double barHeight, required double barWidth}) {
    return boxSize(style, barHeight: barHeight, barWidth: barWidth).width + style.margin.horizontal;
  }

  /// The box of [style], shrunk to fit the bar.
  ///
  /// A margin that leaves no room shrinks the box to nothing rather than to a
  /// negative size, which would fail the bar's layout.
  ///
  /// Too tall, it shrinks whole, both sides by one factor, so a round or square
  /// picture stays round or square. Too wide, only its width gives way and the
  /// picture is fitted into what is left: the box keeps its height, so a plate
  /// meant to fill the bar's height still does on a narrow screen.
  @visibleForTesting
  static Size boxSize(AppBarLeadingStyle style, {required double barHeight, required double barWidth}) {
    final maxHeight = math.max(0.0, barHeight - style.margin.vertical);
    final maxWidth = math.max(0.0, barWidth * maxWidthFraction - style.margin.horizontal);
    final height = style.height ?? (maxHeight - style.padding.vertical);
    final width = style.width ?? height;
    var box = Size(width + style.padding.horizontal, height + style.padding.vertical);
    if (box.height > maxHeight) box = box * (maxHeight / box.height);
    if (box.width > maxWidth) box = Size(maxWidth, box.height);
    return box;
  }

  @override
  Widget build(BuildContext context) {
    final picture = style.picture;
    if (picture == null) return const SizedBox.shrink();

    final box = boxSize(style, barHeight: barHeight, barWidth: barWidth);
    final inner = style.padding.deflateSize(box);

    return Padding(
      padding: style.margin,
      child: Align(
        alignment: Alignment.centerLeft,
        // Decoration only: the title, shown or not, is what names the screen.
        child: ExcludeSemantics(
          child: Container(
            width: box.width,
            height: box.height,
            padding: style.padding,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: style.backgroundColor, borderRadius: style.borderRadius),
            child: picture.svg(
              width: inner.width < 0 ? 0 : inner.width,
              height: inner.height < 0 ? 0 : inner.height,
              fit: style.fit,
              alignment: style.alignment,
            ),
          ),
        ),
      ),
    );
  }
}
