import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/theme.dart';

import 'configurable_theme_image.dart';

/// A themed logo sized for a watch face.
///
/// The theme sizes a logo for a phone: a share of the screen width and
/// paddings of tens of points around it. On a watch only its height counts,
/// and those paddings would shrink the picture itself to a speck, so they are
/// dropped and the logo is fitted into [height]. A screen that sets the
/// logo's room on a watch gives it as [padding], outside that height, and
/// places it across the face with [alignment].
class WatchLogo extends StatelessWidget {
  const WatchLogo({
    super.key,
    required this.style,
    required this.height,
    this.padding = EdgeInsets.zero,
    this.alignment,
    this.fit = BoxFit.scaleDown,
  });

  final ThemeImageStyle? style;
  final double height;

  /// Room around the logo, outside [height].
  final EdgeInsets padding;

  /// Where the logo sits across the room it is given; null centres it in a
  /// box of its own width.
  final AlignmentGeometry? alignment;

  /// How the picture goes into [height]: by default only ever down, so a
  /// small picture stays its size; [BoxFit.contain] grows it to the height,
  /// for a screen that was asked for a size.
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final style = this.style;
    if (style == null) return const SizedBox.shrink();
    final picture = FittedBox(
      fit: fit,
      child: ConfigurableThemeImage(
        style: ThemeImageStyle.merge(style, const ThemeImageStyle(padding: EdgeInsets.zero)),
      ),
    );
    // A FittedBox under a loose height takes its picture's size, so only
    // ever shrinks it; to grow one to [height] the height is made tight.
    Widget logo = fit == BoxFit.scaleDown
        ? ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height),
            child: picture,
          )
        : SizedBox(height: height, child: picture);
    if (padding != EdgeInsets.zero) logo = Padding(padding: padding, child: logo);
    final alignment = this.alignment;
    if (alignment != null) logo = Align(alignment: alignment, child: logo);
    return logo;
  }
}
