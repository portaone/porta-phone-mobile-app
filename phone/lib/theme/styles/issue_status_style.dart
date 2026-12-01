import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The colours a status is said in wherever the app checks and reports one.
class IssueStatusStyle with Diagnosticable {
  IssueStatusStyle({this.ok, this.warning, this.error, this.info});

  /// Passed, granted, reachable.
  final Color? ok;

  /// Works, with something to look at.
  final Color? warning;

  /// Failed, denied, unreachable.
  final Color? error;

  /// Said for information only.
  final Color? info;

  static IssueStatusStyle lerp(IssueStatusStyle? a, IssueStatusStyle? b, double t) {
    return IssueStatusStyle(
      ok: Color.lerp(a?.ok, b?.ok, t),
      warning: Color.lerp(a?.warning, b?.warning, t),
      error: Color.lerp(a?.error, b?.error, t),
      info: Color.lerp(a?.info, b?.info, t),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<Color?>('ok', ok));
    properties.add(DiagnosticsProperty<Color?>('warning', warning));
    properties.add(DiagnosticsProperty<Color?>('error', error));
    properties.add(DiagnosticsProperty<Color?>('info', info));
  }
}
