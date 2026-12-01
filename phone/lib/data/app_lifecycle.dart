import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:webtrit_phone/common/common.dart';

/// The key under which the main isolate mirrors the lifecycle state for the
/// background isolates, which have no binding of their own that would know it.
const _prefsKey = 'app_lifecycle_state';

/// The one source of the application's lifecycle for everything in the main
/// isolate that has to know whether the app is in front.
///
/// Every consumer takes its answer from here instead of observing the binding
/// on its own. A component that kept its own flag had to assume a starting
/// value and learned only from changes; when the platform started the app
/// already out of sight (Android can create the activity under the lock screen
/// and take it through resumed, paused and stopped before the first screen is
/// built) no change ever came, and the component believed for the whole run
/// that the app was in front.
///
/// The rules:
///
/// - [state] is correct from construction: it starts from the state the
///   engine reported last, not from an assumed value, and follows every change
///   after that. It is null while the state is unknown, as with an engine that
///   has no view yet.
/// - [foreground] is true only for [AppLifecycleState.resumed]. Inactive,
///   hidden, paused, detached and unknown (null) are all not in front.
/// - Both notify their listeners only when their value changes, so a walk
///   through inactive, hidden and paused is one change of [foreground].
abstract interface class AppLifecycle {
  /// The application's lifecycle state; null while it is unknown.
  ValueListenable<AppLifecycleState?> get state;

  /// Whether the application is in front: [state] is [AppLifecycleState.resumed].
  ValueListenable<bool> get foreground;
}

/// Whether [state] counts as the application being in front.
bool isAppLifecycleForeground(AppLifecycleState? state) => state == AppLifecycleState.resumed;

/// Whether [state] means the application was put away: paused or detached.
///
/// Narrower than "not in front", for a consumer that must keep working while
/// the app is only out of focus. Inactive and hidden are where the app stays
/// while it is still on screen or a tab away - a window without focus on the
/// web (which reports no paused at all), split screen, a system dialog, the
/// notification shade - and an unknown (null) state must not switch such work
/// off either. The signaling reconnect policy reads this one.
bool isAppLifecycleAway(AppLifecycleState? state) =>
    state == AppLifecycleState.paused || state == AppLifecycleState.detached;

/// The main isolate's [AppLifecycle], read from the Flutter binding.
///
/// It is the only observer of the binding's lifecycle in the app. It seeds
/// [state] from [WidgetsBinding.lifecycleState], which is already correct once
/// the binding is initialized - the engine keeps the last lifecycle message
/// the platform sent and hands it over then - and updates it from
/// [didChangeAppLifecycleState]. Every value is also written to shared
/// preferences, where [AppLifecycleSnapshot] reads it from a background
/// isolate.
///
/// A plain observer rather than an [AppLifecycleListener]: the listener asserts
/// in debug builds that every transition is one the platform could make, and
/// tests that jump between states would trip it.
class PlatformAppLifecycle with WidgetsBindingObserver implements AppLifecycle, Disposable {
  /// Starts observing the binding, which must already be initialized.
  PlatformAppLifecycle(this._sharedPreferences) {
    final initial = WidgetsBinding.instance.lifecycleState;
    _state = ValueNotifier(initial);
    _foreground = ValueNotifier(isAppLifecycleForeground(initial));
    _mirror(initial);
    WidgetsBinding.instance.addObserver(this);
  }

  /// Builds the instance with the application's shared preferences.
  static Future<PlatformAppLifecycle> init() async {
    final sharedPreferences = await SharedPreferences.getInstance();
    return PlatformAppLifecycle(sharedPreferences);
  }

  static Future<PlatformAppLifecycle>? _process;

  /// The process's one source, as a view nothing can release.
  ///
  /// The lifecycle is the process's, not one application run's: a host that
  /// embeds the app hands a mounted root new dependencies and releases the old
  /// ones, while screens and session services built on the old run may still
  /// be listening. The instance behind the view is made once and never
  /// released, and the view is not [Disposable], so a dependency registry that
  /// releases what it owns leaves it alone.
  ///
  /// The pending build is kept, not its result, so a second call made while
  /// the first still waits for shared preferences gets the same instance
  /// instead of a second observer of the binding.
  static Future<AppLifecycle> forProcess() async {
    return _ProcessAppLifecycle(await (_process ??= init()));
  }

  final SharedPreferences _sharedPreferences;

  late final ValueNotifier<AppLifecycleState?> _state;
  late final ValueNotifier<bool> _foreground;

  @override
  ValueListenable<AppLifecycleState?> get state => _state;

  @override
  ValueListenable<bool> get foreground => _foreground;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _mirror(state);
    // The state first, so a listener of [foreground] that reads [state] sees
    // the state that made the change.
    _state.value = state;
    _foreground.value = isAppLifecycleForeground(state);
  }

  void _mirror(AppLifecycleState? state) {
    // An unknown state removes the key rather than leaving the value of an
    // earlier run there, which a background isolate would take as current.
    if (state == null) {
      _sharedPreferences.remove(_prefsKey);
    } else {
      _sharedPreferences.setString(_prefsKey, state.name);
    }
  }

  /// Stops observing the binding; [state] and [foreground] keep their last
  /// values and notify no one again.
  @override
  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    _foreground.dispose();
    _state.dispose();
  }
}

/// [PlatformAppLifecycle.forProcess]'s view: the same values, nothing to release.
final class _ProcessAppLifecycle implements AppLifecycle {
  _ProcessAppLifecycle(this._source);

  final AppLifecycle _source;

  @override
  ValueListenable<AppLifecycleState?> get state => _source.state;

  @override
  ValueListenable<bool> get foreground => _source.foreground;
}

/// The lifecycle state the main isolate wrote last, for a background isolate
/// (the WorkManager dispatcher), which has no binding that would know it.
///
/// It is a snapshot: it is read once and is as old as the main isolate's last
/// change, and null when no main isolate has written one or the last one it
/// wrote was unknown.
abstract final class AppLifecycleSnapshot {
  /// Reads the state the main isolate wrote last.
  static Future<AppLifecycleState?> read() async {
    final sharedPreferences = await SharedPreferences.getInstance();
    // Another isolate wrote it: the cache of this one may predate the write.
    await sharedPreferences.reload();
    final name = sharedPreferences.getString(_prefsKey);
    if (name == null) return null;
    return AppLifecycleState.values.asNameMap()[name];
  }
}
