import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';

/// An [AppLifecycle] a test moves by hand: it starts in [initial] (in front
/// unless told otherwise) and goes wherever [current] is set, with none of the
/// binding's rules about which transitions are possible.
class FakeAppLifecycle implements AppLifecycle {
  FakeAppLifecycle({AppLifecycleState? initial = AppLifecycleState.resumed})
    : _state = ValueNotifier(initial),
      _foreground = ValueNotifier(isAppLifecycleForeground(initial));

  final ValueNotifier<AppLifecycleState?> _state;
  final ValueNotifier<bool> _foreground;

  @override
  ValueListenable<AppLifecycleState?> get state => _state;

  @override
  ValueListenable<bool> get foreground => _foreground;

  /// The state now.
  AppLifecycleState? get current => _state.value;

  /// Moves the app to [value]; listeners hear it at once, the state first.
  set current(AppLifecycleState? value) {
    _state.value = value;
    _foreground.value = isAppLifecycleForeground(value);
  }
}
