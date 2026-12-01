import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';

/// Lets a [State] follow the app lifecycle from the app's one source,
/// [AppLifecycle], which the widget tree provides.
///
/// It subscribes in [initState] and unsubscribes in [dispose], and calls
/// [onAppLifecycleChanged] on every change after that; [appLifecycleState] is
/// the current state at any time, also before the first change. A screen does
/// not observe the binding on its own: an observer hears only the changes, and
/// a screen built while the app is out of sight would never learn where it is.
mixin AppLifecycleAware<T extends StatefulWidget> on State<T> {
  late final ValueListenable<AppLifecycleState?> _appLifecycleState = context.read<AppLifecycle>().state;

  /// The app lifecycle state now; null while it is unknown.
  AppLifecycleState? get appLifecycleState => _appLifecycleState.value;

  /// Whether the app is in front now (see [AppLifecycle.foreground]).
  bool get isAppInForeground => isAppLifecycleForeground(appLifecycleState);

  @override
  void initState() {
    super.initState();
    _appLifecycleState.addListener(_onAppLifecycleStateChanged);
  }

  @override
  void dispose() {
    _appLifecycleState.removeListener(_onAppLifecycleStateChanged);
    super.dispose();
  }

  void _onAppLifecycleStateChanged() => onAppLifecycleChanged(_appLifecycleState.value);

  /// Called on every change of the app lifecycle state, with the new state.
  void onAppLifecycleChanged(AppLifecycleState? state) {}
}
