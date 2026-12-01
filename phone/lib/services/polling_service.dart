import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:clock/clock.dart';
import 'package:logging/logging.dart';
import 'package:rxdart/rxdart.dart';

import 'package:webtrit_phone/common/common.dart';
import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/services/connectivity_service.dart';
import 'package:webtrit_phone/services/polling_task_handle.dart';
import 'package:webtrit_phone/utils/utils.dart';

final _logger = Logger('PollingService');

/// Configuration options for [PollingService].
///
/// - [pauseInBackground] - if `true`, timers run only while the app is in front
///   ([AppLifecycle.foreground]).
/// - [verifyReachabilityOnTick] — if `true`, each tick verifies connectivity
///   using [ConnectivityService.checkConnection] with a TTL cache.
/// - [reachabilityTtl] — TTL for the reachability cache.
/// - [leadingRefreshRequiresVerify] — if `true`, boot/resume/reconnect runs a
///   single fresh connectivity check (shared across all listeners for that cycle).
/// - [jitterRatio] — maximum jitter as a fraction of each interval/backoff
///   to stagger calls (set to 0 in tests for determinism).
/// - [maxBackoff] - caps exponential backoff growth before jitter is added,
///   but never shortens the task's base interval.
class PollingOptions {
  const PollingOptions({
    this.pauseInBackground = true,
    this.verifyReachabilityOnTick = true,
    this.reachabilityTtl = const Duration(seconds: 30),
    this.leadingRefreshRequiresVerify = true,
    this.leadingRefreshMinAgeCap = const Duration(seconds: 30),
    this.jitterRatio = 0.1,
    this.maxBackoff = const Duration(minutes: 5),
  });

  /// Run timers only while the app is in front ([AppLifecycle.foreground]).
  final bool pauseInBackground;

  /// If true, call ConnectivityService.checkConnection() before each tick (with TTL cache).
  final bool verifyReachabilityOnTick;

  /// TTL for reachability cache.
  final Duration reachabilityTtl;

  /// If true, leading refresh (on boot/connect/resume) verifies reachability freshly.
  final bool leadingRefreshRequiresVerify;

  /// Suppress leading refresh after success for min(interval, cap).
  /// Zero disables the gate; periodic and explicit refreshes bypass it.
  final Duration leadingRefreshMinAgeCap;

  /// Maximum random jitter as a fraction of the computed delay.
  final double jitterRatio;

  /// Retry cap before jitter; a longer base interval takes precedence.
  /// The shell supplies its application-configured cap. Direct construction
  /// retains the standalone 5-minute default.
  final Duration maxBackoff;
}

/// Periodic polling service that calls `refresh()` on registered [Refreshable] listeners,
/// accounting for:
/// - network reachability with TTL cache,
/// - app lifecycle (pause in background, resume in foreground),
/// - “leading” refresh on boot/resume/reconnect (single reachability check shared across all listeners),
/// - exponential backoff on consecutive errors,
/// - jitter to spread load.
///
/// Key properties:
/// - **No overlapping calls**: next tick is scheduled only after the previous one finishes
///   (via [FixedDelayScheduler]).
/// - **One reachability check per leading cycle** (boot/resume/reconnect).
/// - **Interval reconfiguration**: re-registering the same listener with a different interval
///   restarts its schedule without an extra leading call.
///
/// Typical use cases:
/// - polling a backend or repository on a base interval,
/// - immediate refresh when network is restored / app resumes,
/// - load control: backoff on errors + jitter.
class PollingService implements Disposable {
  PollingService({
    required ConnectivityService connectivityService,
    required AppLifecycle appLifecycle,
    List<PollingRegistration> registrations = const [],
    PollingOptions options = const PollingOptions(),
    Jitter? jitter,
    BackoffPolicy? backoff,
  }) : _connectivityService = connectivityService,
       _appForeground = appLifecycle.foreground,
       // Where the app is now, not an assumed "in front": a service built while
       // the app is out of sight must not poll until the app comes to the front.
       _isForeground = appLifecycle.foreground.value,
       _options = options,
       _jitter = jitter ?? RandomJitter(maxRatio: options.jitterRatio),
       _backoff = backoff ?? const ExponentialBackoff(),
       _reachability = TtlCache<bool>(ttl: options.reachabilityTtl) {
    if (options.leadingRefreshMinAgeCap.isNegative) {
      throw ArgumentError.value(options.leadingRefreshMinAgeCap, 'leadingRefreshMinAgeCap', 'Must be non-negative');
    }
    _connectivitySub = _connectivityService.connectionStream.listen(_handleConnectivityChange);
    _appForeground.addListener(_handleForegroundChange);

    for (final reg in registrations) {
      register(reg);
    }

    _initializePollingIfConnected();
  }

  final ConnectivityService _connectivityService;
  final ValueListenable<bool> _appForeground;
  final PollingOptions _options;
  final Jitter _jitter;
  final BackoffPolicy _backoff;
  final TtlCache<bool> _reachability;

  late final StreamSubscription<bool> _connectivitySub;

  /// The value of [_appForeground] this service acted on last, so a change is
  /// told apart from a repeat.
  bool _isForeground;
  bool _isConnected = false;
  bool _disposed = false;

  // Connectivity state applied last, null until the first report. Every
  // piece of connectivity evidence - stream events and the boot probe - is
  // applied through [_handleConnectivityChange] in completion order, and only
  // an actual state change starts a leading cycle, so a late or repeated
  // report can neither double the cycle nor wedge the state.
  bool? _lastAppliedConnected;

  // Bumped on every applied connectivity change; a reachability probe that
  // resolves under an older epoch is stale and must not write its result
  // into [_reachability].
  int _connectivityEpoch = 0;

  final Map<Refreshable, _PollingConfig> _pollingConfigs = {};

  /// Register a [listener] with a polling [interval] and return its stable handle.
  ///
  /// If the listener already exists and the interval changes, the schedule is
  /// restarted **without** an extra leading call. For a brand-new listener,
  /// a **group-leading** cycle runs (one reachability check shared by all listeners).
  /// Re-registering the same listener returns the same [PollingTaskHandle].
  PollingTaskHandle register(PollingRegistration registration) {
    if (_disposed) {
      throw StateError('Cannot register a polling task after PollingService.dispose().');
    }

    final listener = registration.listener;
    final newInterval = registration.interval;

    final existed = _pollingConfigs.containsKey(listener);
    final config = _pollingConfigs.putIfAbsent(listener, () {
      final config = _PollingConfig(interval: newInterval);
      config.handle = _PollingTaskHandle(
        runNow: () => _runNow(listener, config),
        invalidate: (after) => _invalidate(listener, config, after),
        unregister: () => unregister(listener),
      );
      return config;
    });

    final intervalChanged = config.interval != newInterval;
    config.interval = newInterval;

    if (intervalChanged) {
      config.nextPeriodicAt = null;
      // Cancel previous schedule (even mid-tick); do not trigger immediate refresh here.
      config.scheduleEpoch++;
      config.scheduler.cancel();
    }

    if (!_shouldRunTimers) {
      if (_lastAppliedConnected == false) _markWaitingForConnectivity(config);
      return config.handle;
    }

    if (!existed) {
      // New listener: run group-leading once for all listeners (single reachability check).
      // We don't force a fresh check if cache was just updated on boot/resume.
      unawaited(_runLeadingForAll(forceCheck: false));
    } else if (intervalChanged) {
      // Existing listener with new interval: just restart its loop without a leading refresh.
      _startPolling(listener); // schedules next run via FixedDelayScheduler
    }
    // If existed && !intervalChanged — nothing to do.

    return config.handle;
  }

  /// Unregister a [listener] and cancel its schedule.
  void unregister(Refreshable listener) {
    final config = _pollingConfigs.remove(listener);
    if (config == null) return;

    config.scheduleEpoch++;
    config.scheduler.cancel();
    _clearInvalidation(config);
    unawaited(config.handle.stop());
  }

  /// Handles the app moving in front or out of it. By default:
  /// - out of front -> stop all schedules,
  /// - into front -> run **group-leading** (a single fresh reachability check shared across listeners).
  void _handleForegroundChange() {
    if (!_options.pauseInBackground) return;

    final wasInForeground = _isForeground;
    _isForeground = _appForeground.value;

    if (_disposed) return;

    if (_isForeground && !wasInForeground) {
      if (_isConnected) {
        // On resume: run group-leading (one reachability check for all listeners).
        unawaited(_runLeadingForAll(forceCheck: true));
      }
    } else if (!_isForeground && wasInForeground) {
      _stopAllTimers();
    }
  }

  @override
  Future<void> dispose() async {
    _appForeground.removeListener(_handleForegroundChange);
    _disposed = true;
    _stopAllTimers();

    final configs = _pollingConfigs.values.toList(growable: false);
    _pollingConfigs.clear();
    for (final config in configs) {
      _clearInvalidation(config);
    }
    await Future.wait([_connectivitySub.cancel(), ...configs.map((config) => config.handle.stop())]);
  }

  bool get _shouldRunTimers => !_disposed && _isConnected && (!_options.pauseInBackground || _isForeground);

  Future<void> _initializePollingIfConnected() async {
    if (_disposed) return;
    _logger.info('PollingService: Initializing polling...');
    final connected = await _connectivityService.checkConnection();
    if (_disposed) return;
    // The boot probe is just one more piece of connectivity evidence: route
    // it through the same single-writer path as stream events.
    _handleConnectivityChange(connected);
  }

  void _handleConnectivityChange(bool connected) {
    if (_disposed) return;

    final changed = connected != _lastAppliedConnected;
    _lastAppliedConnected = connected;
    _isConnected = connected;
    if (!changed) return;

    _connectivityEpoch++;
    // The report that carried this state was itself produced by a liveness
    // probe, so seed the cache with it instead of probing again right away.
    _reachability.set(connected);

    if (_shouldRunTimers) {
      // On boot/(re)connect: group-leading sharing that fresh reachability result.
      unawaited(_runLeadingForAll(forceCheck: false));
    } else {
      _stopAllTimers();
      if (!connected) {
        for (final config in _pollingConfigs.values) {
          _markWaitingForConnectivity(config);
        }
      }
    }
  }

  void _stopAllTimers() {
    for (final c in _pollingConfigs.values) {
      c.scheduleEpoch++;
      c.scheduler.cancel();
      // Do not reset backoff counters here; they reset on success.
    }
  }

  /// Run a single reachability check (optionally forced) and then trigger a leading refresh
  /// for every registered listener using that known reachability result.
  Future<void> _runLeadingForAll({required bool forceCheck}) async {
    if (_disposed || !_shouldRunTimers) return;

    final connectivityEpoch = _connectivityEpoch;
    final reachable = _options.leadingRefreshRequiresVerify ? await _isReachable(force: forceCheck) : true;

    if (_disposed || !_shouldRunTimers || connectivityEpoch != _connectivityEpoch) return;

    for (final e in _pollingConfigs.entries) {
      _triggerOnceWithKnownReachability(e.key, e.value, reachable);
    }
  }

  /// Start the fixed-delay loop for a particular [listener].
  /// Each next tick is scheduled **after** the previous one finishes, with optional
  /// backoff (on errors) and jitter (to spread load).
  void _startPolling(Refreshable listener) {
    final config = _pollingConfigs[listener];
    if (config == null || _disposed || config.scheduler.isActive) return;

    final scheduleEpoch = config.scheduleEpoch;

    FutureOr<Duration> onTick() async {
      if (!_isCurrentSchedule(listener, config, scheduleEpoch)) return Duration.zero;

      final reachable = await _isReachable();
      if (!_isCurrentSchedule(listener, config, scheduleEpoch)) return Duration.zero;

      if (!listener.isActive) {
        unregister(listener);
        return Duration.zero;
      }

      if (!reachable) {
        _markWaitingForConnectivity(config);
        config.nextPeriodicAt = null;
      } else {
        try {
          await _runRefreshCycle(listener, config, trigger: _PollingTrigger.scheduled);
        } catch (_) {
          // The cycle already published and logged the scheduled failure.
        }
      }

      if (!_isCurrentSchedule(listener, config, scheduleEpoch)) return Duration.zero;
      return _periodicDelay(config);
    }

    config.scheduler.start(_periodicDelay(config), onTick);
  }

  /// Resume the existing deadline, sampling jitter only when planning a new tick.
  Duration _periodicDelay(_PollingConfig config) {
    final now = clock.now();
    final deadline = config.nextPeriodicAt ??= now.add(_nextDelay(config));
    final remaining = deadline.difference(now);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  bool _isFresh(_PollingConfig config) {
    final completed = config.lastCompletedState;
    if (completed?.phase != PollingTaskPhase.succeeded) return false;

    final cap = _options.leadingRefreshMinAgeCap;
    final minAge = config.interval < cap ? config.interval : cap;
    final age = clock.now().difference(completed!.lastSuccessAt!);
    return !age.isNegative && age < minAge;
  }

  /// Apply a shared reachability result and check freshness immediately before refresh.
  void _triggerOnceWithKnownReachability(Refreshable listener, _PollingConfig config, bool reachable) {
    final connectivityEpoch = _connectivityEpoch;
    scheduleMicrotask(() async {
      try {
        if (!_shouldRunTimers || _pollingConfigs[listener] != config || connectivityEpoch != _connectivityEpoch) {
          return;
        }
        if (!listener.isActive) {
          unregister(listener);
          return;
        }
        if (!reachable) {
          _markWaitingForConnectivity(config);
          return;
        }
        if (config.inFlight != null) {
          try {
            await config.inFlight;
          } catch (_) {
            // Joining an existing cycle must not start a duplicate refresh.
          }
          return;
        }
        if (!_isDueInvalidation(listener, config) && _isFresh(config)) {
          if (config.handle.state.phase == PollingTaskPhase.waitingForConnectivity) {
            config.handle.emit(config.lastCompletedState!);
          }
          return;
        }

        config.scheduleEpoch++;
        config.scheduler.cancel();
        try {
          await _runRefreshCycle(listener, config, trigger: _PollingTrigger.leading);
        } catch (_) {
          // The cycle already published and logged the scheduled failure.
        }
      } finally {
        if (_shouldRunTimers && _pollingConfigs[listener] == config && !config.scheduler.isActive) {
          _startPolling(listener);
        }
      }
    });
  }

  /// Run immediately or join the listener's current refresh cycle, then place
  /// the next periodic tick one full computed delay after that cycle.
  Future<void> _runNow(Refreshable listener, _PollingConfig config) async {
    if (_disposed || _pollingConfigs[listener] != config || !config.handle.isRegistered) {
      throw StateError('This polling task is no longer registered.');
    }

    if (!listener.isActive) {
      unregister(listener);
      throw StateError('Cannot run an inactive polling task.');
    }

    config.scheduleEpoch++;
    // Invalidate the timer chain while preserving any cycle this call joins.
    config.scheduler.cancel();

    try {
      await _runRefreshCycle(listener, config, trigger: _PollingTrigger.manual);
    } finally {
      if (!_disposed && _pollingConfigs[listener] == config) {
        config.scheduleEpoch++;
        config.scheduler.cancel();
        if (_shouldRunTimers) _startPolling(listener);
      }
    }
  }

  /// Schedule an automatic refresh using trailing-edge debounce.
  void _invalidate(Refreshable listener, _PollingConfig config, Duration after) {
    if (after.isNegative) {
      throw ArgumentError.value(after, 'after', 'must not be negative');
    }
    if (_disposed || _pollingConfigs[listener] != config || !config.handle.isRegistered) {
      throw StateError('This polling task is no longer registered.');
    }

    config.invalidationEpoch++;
    final invalidationEpoch = config.invalidationEpoch;
    config.invalidationPending = true;
    config.invalidationDue = false;
    config.invalidationTimer?.cancel();
    config.invalidationTimer = null;

    void triggerWhenCurrent() {
      if (!_isCurrentInvalidation(listener, config, invalidationEpoch)) return;
      config.invalidationTimer = null;
      config.invalidationDue = true;
      unawaited(_runDueInvalidation(listener, config));
    }

    if (after == Duration.zero) {
      scheduleMicrotask(triggerWhenCurrent);
    } else {
      config.invalidationTimer = Timer(after, triggerWhenCurrent);
    }
  }

  /// Run the pending invalidation when the task becomes eligible. A cycle that
  /// predates its deadline is awaited rather than joined, preserving a
  /// post-invalidation refresh attempt.
  Future<void> _runDueInvalidation(Refreshable listener, _PollingConfig config) async {
    while (_isDueInvalidation(listener, config)) {
      if (!_shouldRunTimers) return;

      if (!listener.isActive) {
        unregister(listener);
        return;
      }

      final inFlight = config.inFlight;
      if (inFlight != null) {
        try {
          await inFlight;
        } catch (_) {
          // The pending invalidation still needs its own automatic attempt.
        }
        continue;
      }

      final invalidationEpoch = config.invalidationEpoch;
      final reachable = await _isReachable();
      if (!_isDueInvalidation(listener, config) || config.invalidationEpoch != invalidationEpoch) continue;
      if (!_shouldRunTimers) return;
      if (!reachable) {
        _markWaitingForConnectivity(config);
        return;
      }
      if (config.inFlight != null) continue;

      config.scheduleEpoch++;
      config.scheduler.cancel();

      try {
        await _runRefreshCycle(listener, config, trigger: _PollingTrigger.invalidated);
      } catch (_) {
        // The cycle already published and logged the automatic failure.
      } finally {
        final shouldSchedule = !_disposed && _shouldRunTimers && _pollingConfigs[listener] == config;
        if (shouldSchedule && !config.scheduler.isActive) {
          _startPolling(listener);
        }
      }
      return;
    }
  }

  /// The only path that invokes [Refreshable.refresh]. It publishes state and
  /// gives all manual callers the same in-flight future. Normal completion,
  /// including a domain-approved no-work attempt, is success. A thrown error is
  /// failure and preserves the original error and stack trace.
  Future<void> _runRefreshCycle(Refreshable listener, _PollingConfig config, {required _PollingTrigger trigger}) {
    final inFlight = config.inFlight;
    if (inFlight != null) return inFlight;

    if (trigger != _PollingTrigger.manual && _isDueInvalidation(listener, config)) {
      _clearInvalidation(config);
    }

    final completer = Completer<void>();
    config.inFlight = completer.future;

    final startedAt = clock.now();
    config.handle.emit(
      PollingTaskState(
        phase: PollingTaskPhase.running,
        lastStartedAt: startedAt,
        lastSuccessAt: config.lastSuccessAt,
        lastFailureAt: config.lastFailureAt,
      ),
    );

    unawaited(() async {
      try {
        await Future.sync(listener.refresh);

        final completedAt = clock.now();
        config.consecutiveErrors = 0;
        config.lastSuccessAt = completedAt;
        config.lastCompletedState = PollingTaskState(
          phase: PollingTaskPhase.succeeded,
          lastStartedAt: startedAt,
          lastSuccessAt: completedAt,
          lastFailureAt: config.lastFailureAt,
        );
        config.handle.emit(config.lastCompletedState!);
        _logger.finest('PollingService: ${trigger.name} refresh succeeded for $listener');
        completer.complete();
      } catch (error, stackTrace) {
        if (trigger != _PollingTrigger.manual) config.consecutiveErrors++;

        final completedAt = clock.now();
        config.lastFailureAt = completedAt;
        config.lastCompletedState = PollingTaskState(
          phase: PollingTaskPhase.failed,
          lastStartedAt: startedAt,
          lastSuccessAt: config.lastSuccessAt,
          lastFailureAt: completedAt,
          error: error,
          stackTrace: stackTrace,
        );
        config.handle.emit(config.lastCompletedState!);
        _logger.warning('PollingService: ${trigger.name} refresh failed for $listener', error, stackTrace);
        completer.completeError(error, stackTrace);
      } finally {
        if (!_disposed && _pollingConfigs[listener] == config) {
          config.nextPeriodicAt = clock.now().add(_nextDelay(config));
        }
        if (identical(config.inFlight, completer.future)) {
          config.inFlight = null;
          if (_shouldRunTimers && _isDueInvalidation(listener, config)) {
            scheduleMicrotask(() => unawaited(_runDueInvalidation(listener, config)));
          }
        }
      }
    }());

    return completer.future;
  }

  bool _isCurrentSchedule(Refreshable listener, _PollingConfig config, int scheduleEpoch) {
    return !_disposed &&
        _shouldRunTimers &&
        _pollingConfigs[listener] == config &&
        config.scheduleEpoch == scheduleEpoch;
  }

  bool _isCurrentInvalidation(Refreshable listener, _PollingConfig config, int invalidationEpoch) {
    return !_disposed &&
        _pollingConfigs[listener] == config &&
        config.invalidationPending &&
        config.invalidationEpoch == invalidationEpoch;
  }

  bool _isDueInvalidation(Refreshable listener, _PollingConfig config) {
    return !_disposed && _pollingConfigs[listener] == config && config.invalidationPending && config.invalidationDue;
  }

  void _clearInvalidation(_PollingConfig config) {
    config.invalidationEpoch++;
    config.invalidationPending = false;
    config.invalidationDue = false;
    config.invalidationTimer?.cancel();
    config.invalidationTimer = null;
  }

  void _markWaitingForConnectivity(_PollingConfig config) {
    final previous = config.handle.state;
    if (!config.handle.isRegistered ||
        previous.phase == PollingTaskPhase.running ||
        previous.phase == PollingTaskPhase.waitingForConnectivity) {
      return;
    }

    config.handle.emit(
      PollingTaskState(
        phase: PollingTaskPhase.waitingForConnectivity,
        lastStartedAt: previous.lastStartedAt,
        lastSuccessAt: previous.lastSuccessAt,
        lastFailureAt: previous.lastFailureAt,
      ),
    );
  }

  /// Reachability check with TTL cache. When [force] is true, the cache is ignored.
  Future<bool> _isReachable({bool force = false}) async {
    if (!force && !_options.verifyReachabilityOnTick) return _isConnected;

    final cached = !force ? _reachability.value : null;
    if (cached != null) return cached;

    _logger.fine('PollingService: Checking reachability...');
    final epoch = _connectivityEpoch;
    final r = await _connectivityService.checkConnection();
    if (_connectivityEpoch == epoch) {
      _reachability.set(r);
    }
    return r;
  }

  /// Compute the next delay based on error backoff and jitter.
  Duration _nextDelay(_PollingConfig c) {
    final raw = _backoff.next(c.consecutiveErrors, c.interval, max: _options.maxBackoff);
    return _jitter.add(raw);
  }
}

enum _PollingTrigger { leading, scheduled, invalidated, manual }

/// Internal per-listener state.
class _PollingConfig {
  _PollingConfig({required this.interval}) : scheduler = FixedDelayScheduler();

  /// Base polling interval for this listener.
  Duration interval;

  /// Fixed-delay scheduler that guarantees no overlapping runs.
  final FixedDelayScheduler scheduler;

  /// Stable public capability for this registration.
  late final _PollingTaskHandle handle;

  /// Shared future for the listener's current refresh cycle.
  Future<void>? inFlight;

  /// Invalidates ticks that crossed an async boundary under an older schedule.
  int scheduleEpoch = 0;

  /// Latest trailing-edge invalidation request. Its epoch invalidates delayed
  /// callbacks and reachability continuations from replaced requests.
  int invalidationEpoch = 0;
  bool invalidationPending = false;
  bool invalidationDue = false;
  Timer? invalidationTimer;

  // Observability / backoff
  int consecutiveErrors = 0;
  DateTime? lastSuccessAt;
  DateTime? lastFailureAt;
  PollingTaskState? lastCompletedState;

  /// Retained across connectivity/lifecycle pauses, including the sampled jitter.
  DateTime? nextPeriodicAt;
}

class _PollingTaskHandle implements PollingTaskHandle {
  _PollingTaskHandle({
    required Future<void> Function() runNow,
    required void Function(Duration after) invalidate,
    required void Function() unregister,
  }) : _runNow = runNow,
       _invalidate = invalidate,
       _unregister = unregister;

  final Future<void> Function() _runNow;
  final void Function(Duration after) _invalidate;
  final void Function() _unregister;
  final BehaviorSubject<PollingTaskState> _states = BehaviorSubject.seeded(
    const PollingTaskState(phase: PollingTaskPhase.idle),
  );

  bool _isRegistered = true;

  @override
  bool get isRegistered => _isRegistered;

  @override
  PollingTaskState get state => _states.value;

  @override
  Stream<PollingTaskState> get states => _states.stream;

  @override
  Future<void> runNow() {
    if (!_isRegistered) {
      return Future.error(StateError('This polling task is no longer registered.'));
    }
    return _runNow();
  }

  @override
  void invalidate({Duration after = Duration.zero}) {
    if (!_isRegistered) {
      throw StateError('This polling task is no longer registered.');
    }
    _invalidate(after);
  }

  @override
  void unregister() {
    if (_isRegistered) _unregister();
  }

  void emit(PollingTaskState state) {
    if (_isRegistered) _states.add(state);
  }

  Future<void> stop() async {
    if (!_isRegistered) return;

    _isRegistered = false;
    final previous = state;
    _states.add(
      PollingTaskState(
        phase: PollingTaskPhase.stopped,
        lastStartedAt: previous.lastStartedAt,
        lastSuccessAt: previous.lastSuccessAt,
        lastFailureAt: previous.lastFailureAt,
        error: previous.error,
        stackTrace: previous.stackTrace,
      ),
    );
    await _states.close();
  }
}

/// A registration for a [Refreshable] listener with a specific polling [interval].
class PollingRegistration {
  const PollingRegistration({required this.listener, required this.interval});

  final Refreshable listener;
  final Duration interval;
}
