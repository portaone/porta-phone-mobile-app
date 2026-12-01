import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/theme/styles/styles.dart';

/// The colours a status is said in - passed, to look at, failed, for
/// information - taken from the theme, so a deployment's theme decides them
/// and every screen that marks a status draws from the same four.
///
/// They are the `statuses.issueStatuses` group of the theme's widget config
/// ([IssueStatusStyles]), with the colour scheme behind each for a theme built
/// without it.
extension StatusColors on ThemeData {
  IssueStatusStyle? get _issue => extension<IssueStatusStyles>()?.primary;

  /// Passed, granted, reachable.
  Color get statusOk => _issue?.ok ?? colorScheme.tertiary;

  /// Works, with something to look at.
  Color get statusWarning => _issue?.warning ?? colorScheme.tertiary;

  /// Failed, denied, unreachable.
  Color get statusError => _issue?.error ?? colorScheme.error;

  /// Said for information only.
  Color get statusInfo => _issue?.info ?? colorScheme.secondary;

  /// Not known yet, or running.
  Color get statusNeutral => colorScheme.onSurfaceVariant;
}
