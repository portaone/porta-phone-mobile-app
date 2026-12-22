import 'dart:async';

import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/app_lifecycle.dart';

import 'package:webtrit_phone/utils/utils.dart';

abstract class ConnectivityService implements Disposable {
  /// Last seen `ConnectivityResult` from any source (initial platform read or
  /// subsequent change event). Always non-null after the service is created.
  ConnectivityResult get currentConnectivityResult;

  /// Stream of raw `ConnectivityResult` values, deduplicated against the cached
  /// current value. Emits only when the OS reports a value different from the
  /// last accepted one. The first event after subscribe that mirrors the cached
  /// initial value is filtered out here - this is the bridge that the plugin's
  /// own `Stream.distinct()` does not cover (plugin compares within stream only;
  /// it does not know about `checkConnectivity()` snapshot reads).
  Stream<ConnectivityResult> get connectivityResultStream;

  /// Every transport in use (Wi-Fi together with a VPN, for instance), where
  /// [currentConnectivityResult] is only the first of them. Never empty: no
  /// network is `[ConnectivityResult.none]`.
  List<ConnectivityResult> get currentConnectivityResults;

  /// [currentConnectivityResults] on each change of the set.
  Stream<List<ConnectivityResult>> get connectivityResultsStream;

  /// Boolean online-state stream that combines OS connectivity with an HTTP
  /// liveness probe via [ConnectivityChecker]. Emits on every change event,
  /// after the probe completes.
  Stream<bool> get connectionStream;

  /// One-shot online check: OS state + HTTP probe.
  Future<bool> checkConnection();

  @override
  Future<void> dispose();
}

class ConnectivityServiceImpl implements ConnectivityService {
  ConnectivityServiceImpl._({
    required Connectivity connectivity,
    required ConnectivityChecker connectivityChecker,
    required AppLifecycle appLifecycle,
    required List<ConnectivityResult> initialResults,
  }) : _connectivity = connectivity,
       _connectivityChecker = connectivityChecker,
       _appLifecycle = appLifecycle,
       _lastResults = _normalized(initialResults),
       _lastResult = initialResults.firstOrNull ?? ConnectivityResult.none {
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(_handleConnectivityChange);
    _appLifecycle.foreground.addListener(_rereadInFront);
  }

  /// Creates a fully-initialised service. Reads the current OS connectivity
  /// state via `checkConnectivity()` to seed the cache before any consumer
  /// subscribes. Must be awaited so the listener's first replayed event is
  /// recognized as a duplicate and filtered.
  ///
  /// The awaited read is a cheap local platform-channel query of the OS
  /// transport state - it performs no network I/O (the HTTP liveness probe runs
  /// later, on change events), so its cost on the bootstrap/splash path is
  /// negligible next to heavier inits such as the DB isolate spawn. An empty
  /// platform result is treated as `ConnectivityResult.none` rather than
  /// throwing, so startup is never blocked by a missing entry.
  ///
  /// [appLifecycle] tells when the app comes in front, where the state is read
  /// again (see [_rereadInFront]).
  ///
  /// [connectivity] is an injection seam for deterministic tests. Production
  /// callers use the default platform plugin instance.
  static Future<ConnectivityServiceImpl> create({
    required ConnectivityChecker connectivityChecker,
    required AppLifecycle appLifecycle,
    Connectivity? connectivity,
  }) async {
    final connectivitySource = connectivity ?? Connectivity();
    final initialResults = await connectivitySource.checkConnectivity();
    return ConnectivityServiceImpl._(
      connectivity: connectivitySource,
      connectivityChecker: connectivityChecker,
      appLifecycle: appLifecycle,
      initialResults: initialResults,
    );
  }

  final Connectivity _connectivity;
  final ConnectivityChecker _connectivityChecker;
  final AppLifecycle _appLifecycle;
  final StreamController<bool> _onlineController = StreamController<bool>.broadcast();
  final StreamController<ConnectivityResult> _resultController = StreamController<ConnectivityResult>.broadcast();
  final StreamController<List<ConnectivityResult>> _resultsController =
      StreamController<List<ConnectivityResult>>.broadcast();
  late final StreamSubscription<List<ConnectivityResult>> _connectivitySubscription;

  ConnectivityResult _lastResult;
  List<ConnectivityResult> _lastResults;

  static List<ConnectivityResult> _normalized(List<ConnectivityResult> results) =>
      List.unmodifiable(results.isEmpty ? const [ConnectivityResult.none] : results);
  int _probeGeneration = 0;
  bool _disposed = false;

  @override
  ConnectivityResult get currentConnectivityResult => _lastResult;

  @override
  Stream<ConnectivityResult> get connectivityResultStream => _resultController.stream;

  @override
  List<ConnectivityResult> get currentConnectivityResults => _lastResults;

  @override
  Stream<List<ConnectivityResult>> get connectivityResultsStream => _resultsController.stream;

  @override
  Stream<bool> get connectionStream => _onlineController.stream;

  @override
  Future<bool> checkConnection() => _checkConnection(_lastResult);

  Future<void> _handleConnectivityChange(List<ConnectivityResult> result) async {
    // Transport values can repeat across a flap (wifi -> none -> wifi), so
    // value equality alone cannot distinguish an old wifi probe from the
    // current one. Every event supersedes all probes started before it.
    final probeGeneration = ++_probeGeneration;
    if (!_isLast(result)) {
      _lastResults = _normalized(result);
      _resultsController.add(_lastResults);
    }
    final next = result.firstOrNull ?? ConnectivityResult.none;
    if (next != _lastResult) {
      _lastResult = next;
      _resultController.add(next);
    }
    final connected = await _checkConnection(next);
    if (!_disposed && probeGeneration == _probeGeneration) {
      _onlineController.add(connected);
    }
  }

  /// Reads the state again when the app comes in front. A lost network seen while
  /// Android blocked the app in the background reads as none, and its unblock
  /// may bring no change event (Android < 10, connectivity_plus <= 7.3.2).
  /// An unchanged read is dropped; an event during the read is newer and wins.
  Future<void> _rereadInFront() async {
    if (!_appLifecycle.foreground.value) return;
    final generation = _probeGeneration;
    final results = await _connectivity.checkConnectivity();
    if (_disposed || generation != _probeGeneration || _isLast(results)) return;
    await _handleConnectivityChange(results);
  }

  bool _isLast(List<ConnectivityResult> results) =>
      const ListEquality<ConnectivityResult>().equals(_normalized(results), _lastResults);

  Future<bool> _checkConnection(ConnectivityResult current) async {
    if (current == ConnectivityResult.none) return false;
    return _connectivityChecker.checkConnection();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _appLifecycle.foreground.removeListener(_rereadInFront);
    _connectivityChecker.dispose();
    _connectivitySubscription.cancel();
    _resultController.close();
    _resultsController.close();
    _onlineController.close();
  }
}
