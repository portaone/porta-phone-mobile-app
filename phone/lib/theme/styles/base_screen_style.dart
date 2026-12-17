import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/widgets/blurred_surface.dart';

import 'app_bar_leading_style.dart';
import 'background_style.dart';

export 'background_style.dart';

/// A base class for screen styles that includes common properties like background.
///
/// This abstract class provides the foundation for screen-specific styles,
/// managing shared attributes such as [BackgroundStyle].
abstract class BaseScreenStyle with Diagnosticable {
  /// Creates a base screen style.
  const BaseScreenStyle({this.background, this.appBarBlurredSurface, this.appBarTheme, this.appBarLeading});

  /// The background style configuration for the screen.
  final BackgroundStyle? background;

  /// Style for the AppBar's BlurredSurface flexibleSpace.
  final BlurredSurfaceStyle? appBarBlurredSurface;

  /// The page-level app bar theme: the page's bar override already cascaded
  /// over the global bar config. Null when the page defines no override.
  final AppBarTheme? appBarTheme;

  /// The page-level leading picture of the main tabs' bar, cascaded the same
  /// way as [appBarTheme]. Null when the page defines no bar override.
  final AppBarLeadingStyle? appBarLeading;

  /// Linearly interpolates between two [BackgroundStyle]s.
  ///
  /// This is a convenience proxy to [BackgroundStyle.lerp].
  static BackgroundStyle? lerp(BackgroundStyle? a, BackgroundStyle? b, double t) {
    return BackgroundStyle.lerp(a, b, t);
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<BackgroundStyle?>('background', background));
    properties.add(DiagnosticsProperty<BlurredSurfaceStyle?>('appBarBlurredSurface', appBarBlurredSurface));
    properties.add(DiagnosticsProperty<AppBarTheme?>('appBarTheme', appBarTheme));
    properties.add(DiagnosticsProperty<AppBarLeadingStyle?>('appBarLeading', appBarLeading));
  }
}
