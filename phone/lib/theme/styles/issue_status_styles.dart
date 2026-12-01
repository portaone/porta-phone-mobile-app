import 'package:material_ui/material_ui.dart';

import 'issue_status_style.dart';

class IssueStatusStyles extends ThemeExtension<IssueStatusStyles> {
  const IssueStatusStyles({required this.primary});

  final IssueStatusStyle primary;

  @override
  ThemeExtension<IssueStatusStyles> copyWith({IssueStatusStyle? primary}) {
    return IssueStatusStyles(primary: primary ?? this.primary);
  }

  @override
  ThemeExtension<IssueStatusStyles> lerp(ThemeExtension<IssueStatusStyles>? other, double t) {
    if (other == null || other is! IssueStatusStyles) {
      return this;
    }

    return IssueStatusStyles(primary: IssueStatusStyle.lerp(primary, other.primary, t));
  }
}
