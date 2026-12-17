import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';

import 'package:signaling_service_android/src/fgs/hub/signaling_hub.dart';
import 'package:signaling_service_android/src/fgs/isolate/signaling_foreground_isolate_manager.dart';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

/// Fake [SignalingModule] that tracks [connect] calls and lets tests control
/// [isConnected] and the event stream directly.
class _FakeSignalingModule extends Fake implements SignalingModule {
  @override
  StateHandshake? get sessionHandshake => null;

  final _controller = StreamController<SignalingModuleEvent>.broadcast();

  int connectCount = 0;
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Stream<SignalingModuleEvent> get events => _controller.stream;

  @override
  void connect() {
    connectCount++;
    _connected = true;
    _controller.add(SignalingConnected());
  }

  @override
  Future<void>? execute(Request request) => null;

  @override
  Future<void> disconnect() async {
    _connected = false;
  }

  @override
  Future<void> dispose() async {
    _connected = false;
    await _controller.close();
  }

  /// Simulates a WebSocket close with code 1002 (protocol error).
  ///
  /// [SignalingModuleImpl._reconnectDelay] maps 1002 to null, so the manager
  /// does not schedule an auto-reconnect -- reproducing the exact scenario
  /// that triggered the bug.
  void simulateDisconnect1002() {
    _connected = false;
    _controller.add(
      SignalingDisconnected(
        code: 1002,
        reason: null,
        knownCode: SignalingDisconnectCode.protocolError,
        recommendedReconnectDelay: null,
      ),
    );
  }

  /// Simulates a disconnect that includes a reconnect delay hint (e.g. code 1001).
  void simulateDisconnectWithDelay(Duration delay) {
    _connected = false;
    _controller.add(
      SignalingDisconnected(
        code: 1001,
        reason: null,
        knownCode: SignalingDisconnectCode.goingAway,
        recommendedReconnectDelay: delay,
      ),
    );
  }

  /// Simulates a connection failure with a delay hint.
  void simulateConnectionFailed(Duration delay) {
    _connected = false;
    _controller.add(
      SignalingConnectionFailed(error: Exception('timeout'), isRepeated: false, recommendedReconnectDelay: delay),
    );
  }
}

/// No-op [SignalingHub] that avoids [IsolateNameServer] and [ReceivePort] in tests.
class _FakeSignalingHub extends Fake implements SignalingHub {
  // ignore: avoid_unused_constructor_parameters
  _FakeSignalingHub(SignalingModule _);

  @override
  bool hasSubscribers = true;

  @override
  void start() {}

  @override
  Future<void> dispose() async {}
}

// ---------------------------------------------------------------------------
// Helper
// ---------------------------------------------------------------------------

/// Creates a manager where the hub reports active subscribers (app is open).
///
/// Reconnect decisions are delegated to the main isolate; the background
/// isolate must not auto-reconnect in this configuration.
SignalingForegroundIsolateManager _makeManager(_FakeSignalingModule module) {
  return SignalingForegroundIsolateManager(
    coreUrl: 'wss://example.com',
    tenantId: 'tenant',
    token: 'tok',
    // moduleFactoryHandle is 0 by default, but _testModuleFactory overrides
    // the handle-resolution path, so 0 does not trigger the "no factory" guard.
    moduleFactory: (_) => module,
    hubFactory: _FakeSignalingHub.new, // hasSubscribers defaults to true
  );
}

/// Creates a manager (with subscribers) where [safetyReconnectGrace] is small
/// enough to test the safety fallback without real-time sleeping.
SignalingForegroundIsolateManager _makeManagerWithSafetyGrace(
  _FakeSignalingModule module, {
  Duration grace = const Duration(milliseconds: 20),
}) {
  return SignalingForegroundIsolateManager(
    coreUrl: 'wss://example.com',
    tenantId: 'tenant',
    token: 'tok',
    safetyReconnectGrace: grace,
    moduleFactory: (_) => module,
    hubFactory: _FakeSignalingHub.new, // hasSubscribers defaults to true
  );
}

/// Creates a manager where the hub reports NO subscribers (app is closed —
/// persistent-service mode). The background isolate must auto-reconnect
/// independently in this configuration.
SignalingForegroundIsolateManager _makeManagerPersistentMode(_FakeSignalingModule module) {
  return SignalingForegroundIsolateManager(
    coreUrl: 'wss://example.com',
    tenantId: 'tenant',
    token: 'tok',
    moduleFactory: (_) => module,
    hubFactory: (m) => _FakeSignalingHub(m)..hasSubscribers = false,
  );
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

// Every test runs under testWidgets so the reconnect timers run on fake time:
// tester.pump(duration) moves the clock, and each test stops the manager at
// its end so no timer is left pending.

const _delay = Duration(milliseconds: 50);

/// Stops [manager] outside the fake clock: stopping awaits a stream
/// cancellation that completes on the real event loop. The reconnect timer is
/// cancelled before that wait, so the fake clock still sees it go.
Future<void> _stop(WidgetTester tester, SignalingForegroundIsolateManager manager) =>
    tester.runAsync(() => manager.handleStatus(enabled: false));

void main() {
  // -------------------------------------------------------------------------
  // Initial start
  // -------------------------------------------------------------------------

  testWidgets('calls connect() on the module on first handleStatus(enabled: true), and only once while connected', (
    tester,
  ) async {
    final module = _FakeSignalingModule();
    final manager = _makeManager(module);

    await manager.handleStatus(enabled: true);
    await tester.pump();
    expect(module.connectCount, 1);

    await manager.handleStatus(enabled: true);
    await tester.pump();
    expect(module.connectCount, 1);

    await _stop(tester, manager);
  });

  // -------------------------------------------------------------------------
  // Reconnect after code-1002 disconnect (the bug scenario)
  // -------------------------------------------------------------------------

  testWidgets('reconnects when handleStatus(enabled: true) is called after a 1002 disconnect '
      'that did not schedule an auto-reconnect', (tester) async {
    final module = _FakeSignalingModule();
    final manager = _makeManager(module);

    // Initial start - module connects.
    await manager.handleStatus(enabled: true);
    await tester.pump();
    expect(module.connectCount, 1);
    expect(module.isConnected, isTrue);

    // WebSocket closes with code 1002. recommendedReconnectDelay == null,
    // so the manager does not schedule an auto-reconnect.
    module.simulateDisconnect1002();
    await tester.pump();
    expect(module.isConnected, isFalse);
    expect(module.connectCount, 1); // still 1 - no auto-reconnect

    // Main isolate detects WiFi restored and calls start() again.
    await manager.handleStatus(enabled: true);
    await tester.pump();

    expect(module.connectCount, 2);

    await _stop(tester, manager);
  });

  // -------------------------------------------------------------------------
  // No auto-reconnect when subscribers present - delegated to main isolate
  // -------------------------------------------------------------------------

  // When the main isolate is subscribed to the hub (app is open), reconnect
  // decisions belong exclusively to SignalingReconnectController. It sends
  // SignalingHubConnectCommand via the hub when it decides to reconnect.
  // The foreground-service isolate must NOT reconnect on its own - doing so
  // would bypass lifecycle guards (e.g. app paused, no active calls) and
  // cause spurious 4502 reconnect loops.

  testWidgets(
    'with the main isolate subscribed, does NOT reconnect after a disconnect or a failure with a delay hint',
    (tester) async {
      for (final drop in <void Function(_FakeSignalingModule)>[
        (m) => m.simulateDisconnectWithDelay(_delay),
        (m) => m.simulateConnectionFailed(_delay),
      ]) {
        final module = _FakeSignalingModule();
        final manager = _makeManager(module);

        await manager.handleStatus(enabled: true);
        await tester.pump();
        expect(module.connectCount, 1);

        drop(module);

        // Wait well past the old reconnect deadline - no reconnect must fire.
        await tester.pump(const Duration(milliseconds: 150));
        expect(module.connectCount, 1, reason: 'isolate must not auto-reconnect; only main isolate may reconnect');

        await _stop(tester, manager);
      }
    },
  );

  // -------------------------------------------------------------------------
  // Persistent-service mode - auto-reconnect when no subscribers (app closed)
  // -------------------------------------------------------------------------

  // In persistent signaling mode the foreground service outlives the app.
  // When the app is closed there are no hub subscribers, so
  // SignalingReconnectController is not running. The background isolate must
  // therefore manage reconnects locally until the app reopens and the main
  // isolate subscribes again.

  testWidgets('with no subscribers, reconnects after a disconnect or a failure when a delay is provided', (
    tester,
  ) async {
    for (final drop in <void Function(_FakeSignalingModule)>[
      (m) => m.simulateDisconnectWithDelay(_delay),
      (m) => m.simulateConnectionFailed(_delay),
    ]) {
      final module = _FakeSignalingModule();
      final manager = _makeManagerPersistentMode(module);

      await manager.handleStatus(enabled: true);
      await tester.pump();
      expect(module.connectCount, 1);

      drop(module);
      await tester.pump(const Duration(milliseconds: 150));

      expect(module.connectCount, 2, reason: 'isolate must auto-reconnect in persistent mode when no subscribers');

      await _stop(tester, manager);
    }
  });

  testWidgets('stop() cancels a pending persistent-mode reconnect timer', (tester) async {
    final module = _FakeSignalingModule();
    final manager = _makeManagerPersistentMode(module);

    await manager.handleStatus(enabled: true);
    await tester.pump();
    expect(module.connectCount, 1);

    module.simulateDisconnectWithDelay(_delay);

    // Stop before the timer fires.
    await _stop(tester, manager);
    await tester.pump(const Duration(milliseconds: 150));

    expect(module.connectCount, 1, reason: 'timer cancelled by stop() - no reconnect after dispose');
  });

  // -------------------------------------------------------------------------
  // Safety reconnect - fallback when main isolate sync does not arrive
  // -------------------------------------------------------------------------

  // When hasSubscribers is true (app open), reconnect decisions normally belong
  // to SignalingReconnectController. If the sync round-trip (startService ->
  // onStartCommand -> synchronizeIsolate -> Pigeon -> handleStatus) fails silently
  // (e.g. Pigeon dropped on MIUI), the safety timer fires after
  // recommendedReconnectDelay + safetyReconnectGrace and reconnects directly.

  testWidgets('safety timer fires and reconnects when main isolate sync never arrives (disconnect or failure)', (
    tester,
  ) async {
    for (final drop in <void Function(_FakeSignalingModule)>[
      (m) => m.simulateDisconnectWithDelay(_delay),
      (m) => m.simulateConnectionFailed(_delay),
    ]) {
      final module = _FakeSignalingModule();
      final manager = _makeManagerWithSafetyGrace(module, grace: const Duration(milliseconds: 20));

      await manager.handleStatus(enabled: true);
      await tester.pump();
      expect(module.connectCount, 1);

      // Reconnect delay 50ms, safety fires at 50+20=70ms.
      drop(module);
      await tester.pump();
      expect(module.connectCount, 1); // no immediate reconnect

      // Wait past safety window - safety timer fires.
      await tester.pump(const Duration(milliseconds: 100));
      expect(module.connectCount, 2, reason: 'safety timer must fire and reconnect');

      await _stop(tester, manager);
    }
  });

  testWidgets('safety timer is cancelled when _start() arrives via main isolate sync', (tester) async {
    final module = _FakeSignalingModule();
    final manager = _makeManagerWithSafetyGrace(module, grace: const Duration(milliseconds: 50));

    await manager.handleStatus(enabled: true);
    await tester.pump();
    expect(module.connectCount, 1);

    module.simulateDisconnectWithDelay(const Duration(milliseconds: 20));
    await tester.pump();

    // Main isolate sync arrives before safety window - cancels timer and reconnects.
    await manager.handleStatus(enabled: true);
    await tester.pump();
    expect(module.connectCount, 2);

    // Wait past safety deadline - must not fire a second reconnect.
    await tester.pump(const Duration(milliseconds: 100));
    expect(module.connectCount, 2, reason: 'safety timer must be cancelled by _start()');

    await _stop(tester, manager);
  });

  testWidgets('safety timer is cancelled on SignalingConnected (connection restored by other means)', (tester) async {
    final module = _FakeSignalingModule();
    final manager = _makeManagerWithSafetyGrace(module, grace: const Duration(milliseconds: 50));

    await manager.handleStatus(enabled: true);
    await tester.pump();
    expect(module.connectCount, 1);

    module.simulateDisconnectWithDelay(const Duration(milliseconds: 20));
    await tester.pump();

    // Simulate the main isolate reconnecting via hub command (not handleStatus),
    // which causes _FakeSignalingModule.connect() to emit SignalingConnected.
    module.connect(); // emits SignalingConnected internally
    await tester.pump();

    final countAfterReconnect = module.connectCount;

    // Safety timer must have been cancelled by the SignalingConnected event.
    await tester.pump(const Duration(milliseconds: 100));
    expect(module.connectCount, countAfterReconnect, reason: 'safety timer must be cancelled on SignalingConnected');

    await _stop(tester, manager);
  });

  testWidgets('a null delay (e.g. code 1002) schedules neither the persistent reconnect nor the safety timer', (
    tester,
  ) async {
    for (final make in <SignalingForegroundIsolateManager Function(_FakeSignalingModule)>[
      _makeManagerPersistentMode,
      (m) => _makeManagerWithSafetyGrace(m, grace: const Duration(milliseconds: 20)),
    ]) {
      final module = _FakeSignalingModule();
      final manager = make(module);

      await manager.handleStatus(enabled: true);
      await tester.pump();
      expect(module.connectCount, 1);

      // code 1002 -> recommendedReconnectDelay == null -> no reconnect
      module.simulateDisconnect1002();
      await tester.pump(const Duration(milliseconds: 150));

      expect(module.connectCount, 1, reason: 'null delay means server rejected reconnect');

      await _stop(tester, manager);
    }
  });

  // -------------------------------------------------------------------------
  // Stop / restart cycle
  // -------------------------------------------------------------------------

  testWidgets('stop disposes the module, and a full restart creates a fresh one', (tester) async {
    final modules = <_FakeSignalingModule>[];
    int callCount = 0;
    final manager = SignalingForegroundIsolateManager(
      coreUrl: 'wss://example.com',
      tenantId: 'tenant',
      token: 'tok',
      moduleFactory: (_) {
        final m = _FakeSignalingModule();
        modules.add(m);
        callCount++;
        return m;
      },
      hubFactory: _FakeSignalingHub.new,
    );

    await manager.handleStatus(enabled: true);
    await tester.pump();

    await _stop(tester, manager);
    expect(modules[0].isConnected, isFalse);

    await manager.handleStatus(enabled: true);
    await tester.pump();

    // Factory must have been called twice - once per start.
    expect(callCount, 2);
    expect(modules[0].connectCount, 1);
    expect(modules[1].connectCount, 1);

    await _stop(tester, manager);
  });
}
