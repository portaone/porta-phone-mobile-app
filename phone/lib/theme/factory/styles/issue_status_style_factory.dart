import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/styles/styles.dart';
import 'package:webtrit_phone/theme/models/models.dart';
import 'package:webtrit_phone/theme/extension/extension.dart';

import '../theme_style_factory.dart';

class IssueStatusStyleFactory implements ThemeStyleFactory<IssueStatusStyles> {
  IssueStatusStyleFactory(this.colors, this.config);

  final ColorScheme colors;
  final IssueStatusesWidgetConfig? config;

  @override
  IssueStatusStyles create() {
    return IssueStatusStyles(
      primary: IssueStatusStyle(
        ok: config?.ok.toColor() ?? colors.tertiary,
        // The scheme has no colour for a warning; the accent is the nearest.
        warning: config?.warning.toColor() ?? colors.tertiary,
        error: config?.error.toColor() ?? colors.error,
        info: config?.info.toColor() ?? colors.secondary,
      ),
    );
  }
}
