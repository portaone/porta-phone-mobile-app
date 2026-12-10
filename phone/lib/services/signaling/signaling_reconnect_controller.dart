import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

import 'package:logging/logging.dart';

import 'package:signaling/signaling.dart';
import 'package:signaling_service/signaling_service.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';

final _logger = Logger('SignalingReconnectController');

/// Carries the full context of a connection failure passed to
/// [SignalingReconnectController.onConnectionFailed].
///
/// - [knownCode] is `null` for initial-connect failures ([SignalingConnectionFailed]),
///   or the decoded [SignalingDisconnectCode] for unexpected disconnects.
/// - [systemCode] and [systemReason] are the raw WebSocket close code and reason
///   from the server, useful for detailed error display.
const kSignalingClientFastReconnectDelay = Duration(seconds: 1);

typedef SignalingFailureInfo = ({SignalingDisconnectCode? knownCode, int? systemCode, String? systemReason});

/// What the call feature tells the session's reconnect policy: the network as
/// the call feature sees it, whether calls are active, and when a call needs
/// the connection now. The policy itself, and the connection, belong to the
/// session ([SignalingReconnectController]), which takes the app lifecycle
/// from [AppLifecycle] itself.
abstract interface class SignalingReconnect {
  void notifyForceReconnect();

  void notifyHasActiveCalls({required bool hasActiveCalls});

  void notifyNetworkAvailable();

  void notifyNetworkUnavailable();
}

/// Centralizes all signaling reconnect logic and connection-failure notification
/// decisions for both the foreground [CallBloc] and background [IsolateManager].
///
/// ## Responsibilities
///
/// - Schedules reconnect timers after [SignalingConnectionFailed] and
///   [SignalingDisconnected] events.
/// - Guards reconnects by whether the app is in front ([AppLifecycle.foreground]),
///   whether calls are active and whether the network is available.
/// - Follows the app moving in front and out of it: in front it reconnects
///   at once, out of front without active calls it stops reconnecting and
///   forgets the session it had, so a drop in the background goes through
///   the consecutive-failure threshold.
/// - When the last active call ends while the app is not in front, stops
///   reconnecting as when the app leaves the front without calls; the
///   connection is kept (in the persistent mode it is the foreground
///   service's, and closing it would lose the next call's hangup).
/// - Tracks consecutive connect failures and calls [onConnectionFailed] only
///   after [notifyAfterConsecutiveFailures] attempts - suppressing spurious
///   toasts for transient failures (e.g. brief DNS unavailability on screen
///   unlock).
/// - Calls [onConnectionFailed] immediately when an established connection is
///   lost, because a previously established session was dropped, which is always
///   user-visible.
/// - Tracks persistent connection availability and calls
///   [onConnectionPresenceChanged] whenever the availability transitions
///   between available and unavailable - suitable for driving a persistent
///   UI indicator (e.g. a "No connection" banner).
///
/// ## Usage
///
/// Feed active-call presence and connectivity events via the `notify*`
/// methods. The controller follows [AppLifecycle.foreground] and subscribes to
/// [SignalingModule.events] internally, and manages the reconnect timer on its
/// own. Consumers must call [dispose] when done.
///
/// ```dart
/// final controller = SignalingReconnectController(
///   signalingModule: module,
///   appLifecycle: context.read<AppLifecycle>(),
///   onConnectionFailed: (failure) => submitNotification(SignalingConnectFailedNotification()),
///   onConnectionPresenceChanged: (isAvailable) => add(_SignalingPresenceChanged(isAvailable)),
/// );
///
/// // On every change of active-call presence:
/// controller.notifyHasActiveCalls(hasActiveCalls: state.isActive);
///
/// // On connectivity change:
/// controller.notifyNetworkAvailable();
/// controller.notifyNetworkUnavailable();
/// ```
class SignalingReconnectController implements SignalingReconnect {
  SignalingReconnectController({
    required SignalingModule signalingModule,
    required AppLifecycle appLifecycle,
    void Function(SignalingFailureInfo)? onConnectionFailed,
    void Function(bool isAvailable)? onConnectionPresenceChanged,
    int notifyAfterConsecutiveFailures = 2,
    bool reconnectEnabled = true,
  }) : assert(notifyAfterConsecutiveFailures >= 1, 'notifyAfterConsecutiveFailures must be >= 1'),
       _module = signalingModule,
       _appState = appLifecycle.state,
       // Where the app is now, not an assumed "in front": a controller built
       // while the app is put away must not reconnect as if it were seen.
       _appActive = !isAppLifecycleAway(appLifecycle.state.value),
       _onConnectionFailed = onConnectionFailed,
       _onConnectionPresenceChanged = onConnectionPresenceChanged,
       _notifyThreshold = notifyAfterConsecutiveFailures,
       _reconnectEnabled = reconnectEnabled {
    _subscription = _module.events.listen(_onEvent);
    _appState.addListener(_onAppStateChanged);
  }

  final SignalingModule _module;
  final ValueListenable<AppLifecycleState?> _appState;
  final void Function(SignalingFailureInfo)? _onConnectionFailed;
  final void Function(bool isAvailable)? _onConnectionPresenceChanged;
  final int _notifyThreshold;
  final bool _reconnectEnabled;

  late final StreamSubscription<SignalingModuleEvent> _subscription;

  /// Tracks whether a connection was successfully established in the current session.
  /// Used to distinguish transient connect failures from established-connection drops.
  bool _wasConnected = false;
  Timer? _reconnectTimer;

  int _consecutiveFailures = 0;

  /// Whether the app is counted as in front: false once it is put away
  /// ([isAppLifecycleAway]: paused, detached), true again only when it is
  /// resumed. Inactive and hidden change nothing: a socket dropped while the
  /// app is merely out of focus (a web window without focus, split screen,
  /// the notification shade) is still reconnected, and an app on its way back
  /// from the background (paused, then inactive) is not counted in front
  /// before it is resumed.
  bool _appActive;
  bool _networkActive = true;
  bool _hasActiveCalls = false;
  bool _disposed = false;

  // Set to true by notifyNetworkAvailable and consumed by the first timer that
  // fires after it. Allows a one-shot opportunistic reconnect when the network
  // is restored while the app is backgrounded with no known active calls —
  // the case where an FCM push was dropped during the offline window and
  // the only way to discover a pending incoming call is to reconnect and read
  // the handshake state from Core.
  bool _networkJustRestored = false;

  /// Last value passed to [_onConnectionPresenceChanged].
  /// Starts as `true` (assumed available) to avoid a spurious "available"
  /// callback on the first [SignalingConnected] event.
  bool _lastPresence = true;

  // ---------------------------------------------------------------------------
  // App lifecycle
  // ---------------------------------------------------------------------------

  void _onAppStateChanged() {
    if (_disposed) return;
    final state = _appState.value;
    if (isAppLifecycleAway(state)) {
      if (!_appActive) return;
      _appActive = false;
      _onAppToBackground();
    } else if (state == AppLifecycleState.resumed) {
      // Every return to resumed - from the background, the notification
      // shade, a system dialog or a hidden web tab - refreshes the
      // connection: a socket that died silently meanwhile is replaced at once
      // instead of on the backoff timer, which a hidden web tab throttles.
      _appActive = true;
      _onAppToForeground();
    }
  }

  /// The app came in front.
  ///
  /// Resets [_wasConnected] and [_consecutiveFailures] to treat the first
  /// post-resume attempt as a fresh session. In persistent-service mode the
  /// background isolate may have reconnected while the app was closed; when
  /// the app reopens the hub replays [SignalingConnected] from its session
  /// buffer, setting [_wasConnected] to true. Without the reset here the
  /// first post-resume connection failure would bypass the
  /// consecutive-failure threshold and fire [onConnectionFailed] immediately.
  void _onAppToForeground() {
    _logger.fine('app in front');
    // Reset only when there are no active calls. During an active call
    // _wasConnected must stay true so a subsequent SignalingConnectionFailed
    // is treated as an established-session drop and notifies immediately.
    // Without active calls this reset prevents a persistent-mode background
    // reconnect (replayed via hub session buffer) from skipping the
    // consecutive-failure threshold on the first post-resume failure.
    if (!_hasActiveCalls) {
      _wasConnected = false;
    }
    _consecutiveFailures = 0;
    _scheduleReconnect(kSignalingClientFastReconnectDelay, force: true);
  }

  /// The app went out of front.
  ///
  /// Without active calls, resets reconnect state so the first post-resume
  /// failure goes through the consecutive-failure threshold. The connection is
  /// kept alive so incoming calls can arrive via WebSocket while the app is
  /// backgrounded.
  /// With active calls the reconnect state is left as it is so the ongoing
  /// call is not interrupted, and reconnects remain enabled (the active-call
  /// guard) so a dropped connection during a call can recover.
  void _onAppToBackground() {
    _logger.fine('app out of front hasActiveCalls=$_hasActiveCalls');
    if (!_hasActiveCalls) {
      // Do not call _module.disconnect() here - the service must stay alive
      // in the background to receive incoming calls via WebSocket.
      // Clear _wasConnected so background connection drops (e.g. Doze) go
      // through the consecutive-failure threshold on resume rather than
      // triggering an immediate onConnectionFailed toast.
      _wasConnected = false;
      _reconnectTimer?.cancel();
      _consecutiveFailures = 0;
    }
  }

  // ---------------------------------------------------------------------------
  // External call activity / connectivity notifications
  // ---------------------------------------------------------------------------

  /// Call when the app needs an immediate reconnect regardless of lifecycle
  /// state - e.g. when a new active call appears while the app is in the
  /// background and the signaling client is not connected.
  ///
  /// Uses [Duration.zero] so the reconnect fires in the next event-loop tick.
  /// Callers (outgoing call start, incoming call answer from push) need the
  /// WebSocket ready as fast as possible; any delay here directly adds latency
  /// before the SDP offer reaches the server.
  ///
  /// Spurious "connection failed" toasts on transient failures are suppressed
  /// by the consecutive-failure threshold, not by this delay, so reducing the
  /// delay here is safe.
  @override
  void notifyForceReconnect() {
    _logger.fine('notifyForceReconnect');
    _scheduleReconnect(Duration.zero, force: true);
  }

  /// Call on every change of active-call presence, in front or not: what the
  /// controller does when the app leaves the front depends on it.
  ///
  /// When [hasActiveCalls] is true the app-active guard is bypassed so that
  /// reconnects triggered by [SignalingConnectionFailed] or an unexpected
  /// [SignalingDisconnected] can still fire during a background call.
  /// When [hasActiveCalls] turns false with the app out of front, the
  /// controller does what it does when the app leaves the front without calls:
  /// it stops reconnecting and keeps the connection, open until the system
  /// closes it, so the next incoming call can arrive over it sooner than its
  /// push. Core sends the push of an incoming call whether or not a connection
  /// is open, so a connection the system closed silently loses no call.
  @override
  void notifyHasActiveCalls({required bool hasActiveCalls}) {
    _logger.fine('notifyHasActiveCalls hasActiveCalls=$hasActiveCalls');
    final callsEnded = _hasActiveCalls && !hasActiveCalls;
    _hasActiveCalls = hasActiveCalls;
    if (callsEnded && !_appActive) {
      _onAppToBackground();
    }
  }

  /// Call when network becomes available ([ConnectivityResult] != none).
  @override
  void notifyNetworkAvailable() {
    _logger.info('notifyNetworkAvailable: isConnected=${_module.isConnected}');
    _networkActive = true;
    _networkJustRestored = true;
    // On a network interface change (e.g. WiFi to LTE) the existing TCP connection
    // may appear alive at the socket level while packets are no longer delivered
    // (zombie connection). Disconnecting here forces the WebSocket to reconnect on
    // the new interface without waiting for the ping timeout (~20s). On platforms
    // where the OS already closes stale sockets on interface change (e.g. Android),
    // isConnected will already be false and this call is a no-op.
    //
    // Fire-and-forget: disconnect() emits SignalingDisconnecting synchronously
    // before any suspension point, resetting isConnected so the connect() call
    // below proceeds without waiting for TCP teardown. Awaiting disconnect()
    // would block this handler for up to ~75s on a zombie TCP (OS-level TCP
    // retransmission timeout) since the close frame cannot be delivered on the
    // dead interface.
    if (_module.isConnected) {
      _logger.fine('notifyNetworkAvailable: disconnecting stale connection to reconnect on new interface');
      _module.disconnect().ignore();
    }
    _scheduleReconnect(kSignalingClientFastReconnectDelay);
  }

  /// Call when network is lost ([ConnectivityResult.none]).
  @override
  void notifyNetworkUnavailable() {
    _logger.info('notifyNetworkUnavailable: isConnected=${_module.isConnected}');
    _networkActive = false;
    _disconnect();
    _emitPresence(false);
  }

  // ---------------------------------------------------------------------------
  // SignalingModule event handler
  // ---------------------------------------------------------------------------

  void _onEvent(SignalingModuleEvent event) {
    switch (event) {
      case SignalingConnected():
        _logger.fine('_onEvent: connected - resetting failure counter');
        _wasConnected = true;
        _consecutiveFailures = 0;
        _reconnectTimer?.cancel();
        _emitPresence(true);

      // Covers two scenarios:
      // 1. Initial connect attempt failed before a session was established -
      //    may be transient, notify only after [_notifyThreshold] consecutive failures.
      // 2. An error fired on an already-established WebSocket connection -
      //    always notify immediately because the user-visible session was lost.
      //
      // Notifications are suppressed when the app is inactive and there are no
      // active calls: in persistent-service mode the background isolate can
      // reconnect while the app is closed, and notifying at that point would
      // queue a toast that surfaces incorrectly when the app resumes.
      case SignalingConnectionFailed(:final recommendedReconnectDelay):
        if (_wasConnected) {
          _logger.fine('_onEvent: connection lost after established session - notifying immediately');
          _wasConnected = false;
          _consecutiveFailures = 0;
          if (_appActive || _hasActiveCalls) {
            _onConnectionFailed?.call((knownCode: null, systemCode: null, systemReason: null));
          } else {
            _logger.info('_onEvent: suppressing notification - app inactive, no active calls');
          }
          _emitPresence(false);
        } else {
          _consecutiveFailures++;
          _logger.fine('_onEvent: connection failed (consecutive=$_consecutiveFailures)');
          if (_consecutiveFailures == _notifyThreshold) {
            _logger.info('_onEvent: notifying - consecutive failures reached threshold ($_notifyThreshold)');
            if (_appActive || _hasActiveCalls) {
              _onConnectionFailed?.call((knownCode: null, systemCode: null, systemReason: null));
            } else {
              _logger.info('_onEvent: suppressing notification - app inactive, no active calls');
            }
            _emitPresence(false);
          }
        }
        _scheduleReconnect(recommendedReconnectDelay);

      // Unexpected TCP-level close without a preceding error event.
      // Notify only when a session was actually established (_wasConnected) to
      // avoid a spurious toast when _connectAsync closes a stale socket during
      // the post-Doze forced reconnect on app resume (WT-1337).
      case SignalingDisconnected(:final recommendedReconnectDelay, :final knownCode, :final code, :final reason)
          when recommendedReconnectDelay != null:
        final wasEstablished = _wasConnected;
        _wasConnected = false;
        _consecutiveFailures = 0;
        if (wasEstablished && (_appActive || _hasActiveCalls)) {
          _logger.fine('_onEvent: unexpected disconnect - notifying immediately');
          _onConnectionFailed?.call((knownCode: knownCode, systemCode: code, systemReason: reason));
        } else if (!wasEstablished) {
          _logger.info('_onEvent: suppressing disconnect notification - no established session');
        } else {
          _logger.info('_onEvent: suppressing notification - app inactive, no active calls');
        }
        _emitPresence(false);
        _scheduleReconnect(recommendedReconnectDelay);

      // Intentional disconnect (recommendedReconnectDelay == null) - no action.
      case SignalingDisconnected():
        break;

      default:
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  void _scheduleReconnect(Duration delay, {bool force = false}) {
    if (!_reconnectEnabled) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (_disposed) return;

      final networkJustRestored = _networkJustRestored;
      _networkJustRestored = false;

      _logger.fine(
        '_scheduleReconnect timer fired after $delay - '
        'appActive=$_appActive networkActive=$_networkActive '
        'force=$force connected=${_module.isConnected} '
        'networkJustRestored=$networkJustRestored',
      );

      if (!force && !_appActive && !_hasActiveCalls) {
        if (!networkJustRestored) {
          _logger.info('_scheduleReconnect: skipped - app not active and no active calls');
          return;
        }
        _logger.info('_scheduleReconnect: network-restore opportunistic reconnect');
      }
      if (!force && !_networkActive) {
        _logger.info('_scheduleReconnect: skipped - network unavailable');
        return;
      }
      if (!force && _module.isConnected) {
        _logger.info('_scheduleReconnect: skipped - already connected');
        return;
      }

      _logger.log(
        _module.isConnected ? Level.FINE : Level.INFO,
        '_scheduleReconnect: calling connect (force=$force isConnected=${_module.isConnected})',
      );
      _module.connect();
    });
  }

  void _disconnect() {
    _reconnectTimer?.cancel();
    _consecutiveFailures = 0;
    _module.disconnect().ignore();
  }

  void _emitPresence(bool isAvailable) {
    if (_lastPresence == isAvailable) return;
    _lastPresence = isAvailable;
    _logger.info('_emitPresence: connection presence changed -> isAvailable=$isAvailable');
    _onConnectionPresenceChanged?.call(isAvailable);
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  void dispose() {
    _disposed = true;
    _appState.removeListener(_onAppStateChanged);
    _reconnectTimer?.cancel();
    _subscription.cancel().ignore();
  }
}
