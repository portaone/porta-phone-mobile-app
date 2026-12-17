import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/models/models.dart';

/// The picture a brand puts in the leading corner of the main tabs' app bar.
///
/// One box with a picture in it: the box is [width] x [height] plus [padding],
/// [margin] keeps it off the bar's edges and off the title, [backgroundColor]
/// fills it and [borderRadius] rounds it; the picture is drawn into it by
/// [fit] and [alignment]. Whether the app name still follows it is [showTitle].
///
/// A style with no [picture] is a bar with nothing in the corner: a page uses
/// it to drop the picture the global bar has.
@immutable
class AppBarLeadingStyle extends ThemeExtension<AppBarLeadingStyle> with Diagnosticable {
  const AppBarLeadingStyle({
    this.picture,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.centerLeft,
    this.margin = EdgeInsets.zero,
    this.padding = EdgeInsets.zero,
    this.borderRadius = BorderRadius.zero,
    this.backgroundColor,
    this.showTitle = true,
  });

  /// Nothing in the corner.
  static const none = AppBarLeadingStyle();

  final ThemeSvgAsset? picture;

  /// The picture's width; its [height] when null, which makes the box square.
  final double? width;

  /// The picture's height; the bar's height less the vertical [margin] and
  /// [padding] when null.
  final double? height;

  final BoxFit fit;
  final AlignmentGeometry alignment;
  final EdgeInsets margin;
  final EdgeInsets padding;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final bool showTitle;

  @override
  AppBarLeadingStyle copyWith({
    ThemeSvgAsset? picture,
    double? width,
    double? height,
    BoxFit? fit,
    AlignmentGeometry? alignment,
    EdgeInsets? margin,
    EdgeInsets? padding,
    BorderRadius? borderRadius,
    Color? backgroundColor,
    bool? showTitle,
  }) {
    return AppBarLeadingStyle(
      picture: picture ?? this.picture,
      width: width ?? this.width,
      height: height ?? this.height,
      fit: fit ?? this.fit,
      alignment: alignment ?? this.alignment,
      margin: margin ?? this.margin,
      padding: padding ?? this.padding,
      borderRadius: borderRadius ?? this.borderRadius,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      showTitle: showTitle ?? this.showTitle,
    );
  }

  /// A picture cannot be blended, so the style switches halfway through a
  /// theme change rather than drawing two pictures over each other.
  @override
  AppBarLeadingStyle lerp(AppBarLeadingStyle? other, double t) => other == null || t < 0.5 ? this : other;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(FlagProperty('picture', value: picture != null, ifTrue: 'picture', ifFalse: 'none'))
      ..add(DoubleProperty('width', width))
      ..add(DoubleProperty('height', height))
      ..add(EnumProperty<BoxFit>('fit', fit))
      ..add(DiagnosticsProperty<AlignmentGeometry>('alignment', alignment))
      ..add(DiagnosticsProperty<EdgeInsets>('margin', margin))
      ..add(DiagnosticsProperty<EdgeInsets>('padding', padding))
      ..add(DiagnosticsProperty<BorderRadius>('borderRadius', borderRadius))
      ..add(ColorProperty('backgroundColor', backgroundColor))
      ..add(FlagProperty('showTitle', value: showTitle, ifTrue: 'showTitle'));
  }
}
