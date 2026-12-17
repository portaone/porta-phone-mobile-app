import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/theme.dart';

import '../theme_style_factory.dart';

/// Turns a bar's leading picture config into the style the main tabs' bar reads.
///
/// A config that is hidden, names no picture, or names one that cannot be
/// opened gives [AppBarLeadingStyle.none]: the corner stays empty rather than
/// holding an empty box the size of a logo.
class AppBarLeadingStyleFactory implements ThemeStyleFactory<AppBarLeadingStyle> {
  const AppBarLeadingStyleFactory(this.config);

  final AppBarLeadingConfig? config;

  @override
  AppBarLeadingStyle create() {
    final config = this.config;
    if (config == null || config.hidden == true) return AppBarLeadingStyle.none;
    final picture = config.image?.uri?.toThemeSvgAsset();
    if (picture == null) return AppBarLeadingStyle.none;

    return AppBarLeadingStyle(
      picture: picture,
      width: config.width,
      height: config.height,
      fit: config.fit?.boxFit ?? BoxFit.contain,
      alignment: config.alignment?.geometry ?? Alignment.centerLeft,
      padding: config.padding?.toEdgeInsets() ?? EdgeInsets.zero,
      margin: config.margin?.toEdgeInsets() ?? _defaultMargin,
      borderRadius: config.borderRadius?.toBorderRadius() ?? BorderRadius.zero,
      backgroundColor: config.backgroundColor?.toColor(),
      showTitle: config.showTitle ?? true,
    );
  }

  /// The bar's own start inset and gap: the picture sits where the title would
  /// start, and the title keeps the distance the framework puts after a
  /// leading widget.
  static const _defaultMargin = EdgeInsets.only(left: NavigationToolbar.kMiddleSpacing, right: 8);
}

extension BorderRadiusConfigMapper on BorderRadiusConfig {
  BorderRadius toBorderRadius() => BorderRadius.only(
    topLeft: Radius.circular(topLeft),
    topRight: Radius.circular(topRight),
    bottomLeft: Radius.circular(bottomLeft),
    bottomRight: Radius.circular(bottomRight),
  );
}
