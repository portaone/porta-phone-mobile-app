import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';

import 'package:signaling_service_ios/src/plugin.dart';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

class _FakeSignalingClient extends Fake implements WebtritSignalingClient {
  StateHandshakeHandler? _onStateHandshake;
  ErrorHandler? _onError;
  DisconnectHandler? _onDisconnect;

  bool disconnected = false;

  @override
  void listen({
    required StateHandshakeHandler onStateHandshake,
    required EventHandler onEvent,
    required ErrorHandler onError,
    required DisconnectHandler onDisconnect,
  }) {
    _onStateHandshake = onStateHandshake;
    _onError = onError;
    _onDisconnect = onDisconnect;
  }

  @override
  Future<void> disconnect([int? code, String? reason]) async {
    disconnected = true;
  }

  @override
  Future<void> execute(Request request, [Duration? timeout]) async {}

  void injectHandshake(StateHandshake handshake) => _onStateHandshake?.call(handshake);
  void injectDisconnect(int? code, String? reason) => _onDisconnect?.call(code, reason);
  void injectError(Object error) => _onError?.call(error, null);
}

// ---------------------------------------------------------------------------
// Minimal SignalingModule implementation for tests
// ---------------------------------------------------------------------------

/// A minimal [SignalingModule] backed by a [_FakeSignalingClient].
///
/// Used in place of the deleted per-platform SignalingModule class.
class _FakeSignalingModule implements SignalingModule {
  @override
  StateHandshake? get sessionHandshake => null;

  _FakeSignalingModule(this._client);

  final _FakeSignalingClient _client;
  final _controller = StreamController<SignalingModuleEvent>.broadcast();
  final List<SignalingModuleEvent> _buffer = [];
  bool _disposed = false;
  bool _isConnected = false;

  @override
  Stream<SignalingModuleEvent> get events {
    final sink = StreamController<SignalingModuleEvent>(sync: true);
    final sub = _controller.stream.listen(sink.add, onError: sink.addError, onDone: sink.close);
    sink.onCancel = sub.cancel;
    for (final e in List<SignalingModuleEvent>.of(_buffer)) {
      sink.add(e);
    }
    return sink.stream;
  }

  @override
  bool get isConnected => _isConnected;

  @override
  void connect() {
    if (_disposed) return;
    _buffer.clear();
    _emit(SignalingConnecting());
    _client.listen(
      onStateHandshake: (h) {
        if (!_disposed) _emit(SignalingHandshakeReceived(handshake: h));
      },
      onEvent: (e) {
        if (!_disposed) _emit(SignalingProtocolEvent(event: e));
      },
      onError: (e, [st]) {
        if (!_disposed) {
          _isConnected = false;
          _emit(
            SignalingConnectionFailed(
              error: e,
              isRepeated: false,
              recommendedReconnectDelay: const Duration(seconds: 3),
            ),
          );
        }
      },
      onDisconnect: (code, reason) {
        if (!_disposed) {
          _isConnected = false;
          final known = SignalingDisconnectCode.values.byCode(code ?? -1);
          Duration? delay;
          if (known == SignalingDisconnectCode.controllerForceAttachClose) {
            delay = Duration.zero;
          } else if (known == SignalingDisconnectCode.protocolError) {
            delay = null;
          } else {
            delay = const Duration(seconds: 3);
          }
          _emit(SignalingDisconnected(code: code, reason: reason, knownCode: known, recommendedReconnectDelay: delay));
        }
      },
    );
    _isConnected = true;
    _emit(SignalingConnected());
  }

  @override
  Future<void> disconnect() async {
    if (!_isConnected) return;
    _isConnected = false;
    _emit(SignalingDisconnecting());
    await _client.disconnect();
  }

  @override
  Future<void>? execute(Request request) {
    if (!_isConnected) return null;
    return _client.execute(request);
  }

  @override
  void cancelRequestsByCallId(String callId) {}

  @override
  void clearTerminatingMark(String callId) {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await disconnect();
    _buffer.clear();
    await _controller.close();
  }

  void _emit(SignalingModuleEvent event) {
    if (_controller.isClosed) return;
    _buffer.add(event);
    _controller.add(event);
  }
}

// ---------------------------------------------------------------------------
// Factory helpers
// ---------------------------------------------------------------------------

SignalingModuleFactory _successFactory(_FakeSignalingClient client) {
  return (SignalingServiceConfig config) => _FakeSignalingModule(client);
}

SignalingModuleFactory _failingFactory(Object error) {
  return (SignalingServiceConfig config) => _FailingSignalingModule(error);
}

/// A [SignalingModule] whose connect() immediately emits a connection failure.
class _FailingSignalingModule implements SignalingModule {
  @override
  StateHandshake? get sessionHandshake => null;

  _FailingSignalingModule(this._error);

  final Object _error;
  final _controller = StreamController<SignalingModuleEvent>.broadcast();
  final List<SignalingModuleEvent> _buffer = [];
  bool _disposed = false;

  @override
  Stream<SignalingModuleEvent> get events {
    final sink = StreamController<SignalingModuleEvent>(sync: true);
    final sub = _controller.stream.listen(sink.add, onError: sink.addError, onDone: sink.close);
    sink.onCancel = sub.cancel;
    for (final e in List<SignalingModuleEvent>.of(_buffer)) {
      sink.add(e);
    }
    return sink.stream;
  }

  @override
  bool get isConnected => false;

  @override
  void connect() {
    if (_disposed) return;
    _buffer.clear();
    _emit(SignalingConnecting());
    Future<void>.microtask(() {
      if (!_disposed) {
        _emit(
          SignalingConnectionFailed(
            error: _error,
            isRepeated: false,
            recommendedReconnectDelay: const Duration(seconds: 3),
          ),
        );
      }
    });
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<void>? execute(Request request) => null;

  @override
  void cancelRequestsByCallId(String callId) {}

  @override
  void clearTerminatingMark(String callId) {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _buffer.clear();
    await _controller.close();
  }

  void _emit(SignalingModuleEvent event) {
    if (_controller.isClosed) return;
    _buffer.add(event);
    _controller.add(event);
  }
}

// ---------------------------------------------------------------------------
// Config fixture
// ---------------------------------------------------------------------------

const _kConfig = SignalingServiceConfig(coreUrl: 'wss://example.com', tenantId: 'tenant', token: 'tok');

// ---------------------------------------------------------------------------
// Helper: build a plugin with a module factory already registered
// ---------------------------------------------------------------------------

WebtritSignalingServiceIos _buildPlugin(SignalingModuleFactory factory) {
  final plugin = WebtritSignalingServiceIos.forTesting();
  plugin.setModuleFactory(factory);
  return plugin;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  // -------------------------------------------------------------------------
  // start()
  // -------------------------------------------------------------------------

  group('WebtritSignalingServiceIos -- start()', () {
    test('calling start() twice replaces the module and disposes the previous one', () async {
      final client1 = _FakeSignalingClient();
      final client2 = _FakeSignalingClient();
      var callCount = 0;

      final plugin = _buildPlugin((SignalingServiceConfig config) {
        callCount++;
        return _FakeSignalingModule(callCount == 1 ? client1 : client2);
      });
      addTearDown(plugin.dispose);

      final events = <SignalingModuleEvent>[];
      plugin.events.listen(events.add);

      await plugin.start(_kConfig);
      await Future<void>.delayed(Duration.zero);

      await plugin.start(_kConfig);
      await Future<void>.delayed(Duration.zero);

      // First client disconnected when module was torn down
      expect(client1.disconnected, isTrue);
      // New session events appeared
      expect(events.whereType<SignalingConnected>(), hasLength(2));
    });
  });

  // -------------------------------------------------------------------------
  // execute()
  // -------------------------------------------------------------------------

  group('WebtritSignalingServiceIos -- execute()', () {
    test('throws NotConnectedException before start() and when the connection failed', () async {
      final plugin = _buildPlugin(_failingFactory(Exception('refused')));
      addTearDown(plugin.dispose);

      await expectLater(
        plugin.execute(HangupRequest(transaction: 'tx-1', line: 1, callId: 'c1')),
        throwsA(isA<NotConnectedException>()),
      );

      await plugin.start(_kConfig);
      await Future<void>.delayed(Duration.zero);

      await expectLater(
        plugin.execute(HangupRequest(transaction: 'tx-2', line: 1, callId: 'c2')),
        throwsA(isA<NotConnectedException>()),
      );
    });
  });

  // -------------------------------------------------------------------------
  // dispose()
  // -------------------------------------------------------------------------

  group('WebtritSignalingServiceIos -- dispose()', () {
    test('leaves the events stream open for the next start()', () async {
      // The plugin is a process-wide singleton: a subscriber made before a logout
      // has to go on receiving after the login that follows. A closed stream would
      // end that subscription with onDone and nothing would tell the subscriber.
      final plugin = _buildPlugin(_successFactory(_FakeSignalingClient()));
      addTearDown(plugin.dispose);

      final events = <SignalingModuleEvent>[];
      var done = false;
      plugin.events.listen(events.add, onDone: () => done = true);

      await plugin.start(_kConfig);
      await Future<void>.delayed(Duration.zero);
      await plugin.dispose();
      await Future<void>.delayed(Duration.zero);

      expect(done, isFalse);

      events.clear();
      await plugin.start(_kConfig);
      await Future<void>.delayed(Duration.zero);

      expect(done, isFalse);
      expect(events.whereType<SignalingConnected>(), hasLength(1));
    });
  });

  // -------------------------------------------------------------------------
  // updateMode() -- no-op on iOS
  // -------------------------------------------------------------------------

  // -------------------------------------------------------------------------
  // setCallEventHandler() -- no-op on iOS
  // -------------------------------------------------------------------------

  // -------------------------------------------------------------------------
  // Late subscriber replay via plugin events stream
  // -------------------------------------------------------------------------

  group('WebtritSignalingServiceIos -- events late subscriber', () {
    test('late subscriber receives buffered session events via Stream.multi replay', () async {
      final client = _FakeSignalingClient();
      final plugin = _buildPlugin(_successFactory(client));
      addTearDown(plugin.dispose);

      await plugin.start(_kConfig);
      await Future<void>.delayed(Duration.zero);

      // plugin.events uses Stream.multi which replays _sessionBuffer to every
      // new subscriber, matching the Android plugin behaviour.
      final late = <SignalingModuleEvent>[];
      plugin.events.listen(late.add);
      await Future<void>.delayed(Duration.zero);

      expect(late.whereType<SignalingConnecting>(), hasLength(1));
      expect(late.whereType<SignalingConnected>(), hasLength(1));
    });
  });
}
