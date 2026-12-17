/// Integration tests for [SignalingHub] <-> [SignalingHubClient] IPC.
///
/// These tests run entirely within a single Dart isolate -- they exercise the
/// real [ReceivePort]/[SendPort] path and [IsolateNameServer] registration
/// without spawning a background isolate or touching the Android service.
///
/// All tests are sequential; each tearDown disposes the hub and removes the
/// port name mapping so the next test starts clean.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ssl_certificates/ssl_certificates.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';

import 'package:signaling_service_android/src/fgs/hub/signaling_hub.dart';
import 'package:signaling_service_android/src/fgs/hub/signaling_hub_client.dart';

// ---------------------------------------------------------------------------
// Local SignalingClientFactory typedef (mirrors the deleted per-platform type)
// ---------------------------------------------------------------------------

typedef _SignalingClientFactory =
    Future<WebtritSignalingClient> Function({
      required Uri url,
      required String tenantId,
      required String token,
      required Duration connectionTimeout,
      required TrustedCertificates certs,
      required bool force,
    });

// ---------------------------------------------------------------------------
// Local SignalingModule (mirrors the deleted per-platform implementation)
// ---------------------------------------------------------------------------

class _SignalingModule implements SignalingModule {
  @override
  StateHandshake? get sessionHandshake => null;

  _SignalingModule({
    required this.coreUrl,
    required this.tenantId,
    required this.token,
    required this.trustedCertificates,
    required this.signalingClientFactory,
  });

  final String coreUrl;
  final String tenantId;
  final String token;
  final TrustedCertificates trustedCertificates;
  final _SignalingClientFactory signalingClientFactory;

  final _controller = StreamController<SignalingModuleEvent>.broadcast();
  final List<SignalingModuleEvent> _sessionBuffer = [];

  WebtritSignalingClient? _client;
  bool _disposed = false;
  String? _lastConnectErrorString;

  WebtritSignalingClient? get signalingClient => _client;

  @override
  Stream<SignalingModuleEvent> get events {
    final sink = StreamController<SignalingModuleEvent>(sync: true);
    final sub = _controller.stream.listen(sink.add, onError: sink.addError, onDone: sink.close);
    sink.onCancel = sub.cancel;
    for (final e in List<SignalingModuleEvent>.of(_sessionBuffer)) {
      sink.add(e);
    }
    return sink.stream;
  }

  @override
  bool get isConnected => _client != null;

  @override
  void connect() {
    if (_disposed) return;
    unawaited(_connectAsync());
  }

  @override
  Future<void> disconnect() async {
    final client = _client;
    if (client == null) return;
    _client = null;
    _emit(SignalingDisconnecting());
    try {
      await client.disconnect(SignalingDisconnectCode.goingAway.code);
    } catch (_) {}
  }

  @override
  Future<void>? execute(Request request) => _client?.execute(request);

  @override
  void cancelRequestsByCallId(String callId) {}

  @override
  void clearTerminatingMark(String callId) {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _sessionBuffer.clear();
    await disconnect();
    await _controller.close();
  }

  Future<void> _connectAsync() async {
    final existing = _client;
    if (existing != null) {
      _client = null;
      try {
        await existing.disconnect();
      } catch (_) {}
    }
    if (_disposed) return;
    _sessionBuffer.clear();
    _emit(SignalingConnecting());
    try {
      final url = Uri.parse(coreUrl).replace(scheme: coreUrl.startsWith('https') ? 'wss' : 'ws');
      final client = await signalingClientFactory(
        url: url,
        tenantId: tenantId,
        token: token,
        connectionTimeout: const Duration(seconds: 10),
        certs: trustedCertificates,
        force: true,
      );
      if (_disposed) {
        try {
          await client.disconnect();
        } catch (_) {}
        return;
      }
      client.listen(
        onStateHandshake: (h) {
          if (!_disposed) _emit(SignalingHandshakeReceived(handshake: h));
        },
        onEvent: (e) {
          if (!_disposed) _emit(SignalingProtocolEvent(event: e));
        },
        onError: (e, [st]) {
          if (!_disposed) {
            _client = null;
            final es = e.toString();
            final rep = _lastConnectErrorString == es;
            _lastConnectErrorString = es;
            _emit(
              SignalingConnectionFailed(
                error: e,
                isRepeated: rep,
                recommendedReconnectDelay: const Duration(seconds: 3),
              ),
            );
          }
        },
        onDisconnect: (code, reason) {
          if (!_disposed) {
            _client = null;
            final known = SignalingDisconnectCode.values.byCode(code ?? -1);
            Duration? delay;
            if (known == SignalingDisconnectCode.controllerForceAttachClose) {
              delay = Duration.zero;
            } else if (known == SignalingDisconnectCode.protocolError) {
              delay = null;
            } else {
              delay = const Duration(seconds: 3);
            }
            _emit(
              SignalingDisconnected(code: code, reason: reason, knownCode: known, recommendedReconnectDelay: delay),
            );
          }
        },
      );
      _client = client;
      _lastConnectErrorString = null;
      _emit(SignalingConnected());
    } catch (e) {
      if (_disposed) return;
      final es = e.toString();
      final rep = _lastConnectErrorString == es;
      _lastConnectErrorString = es;
      _emit(
        SignalingConnectionFailed(error: e, isRepeated: rep, recommendedReconnectDelay: const Duration(seconds: 3)),
      );
    }
  }

  void _emit(SignalingModuleEvent event) {
    if (_controller.isClosed) return;
    _sessionBuffer.add(event);
    _controller.add(event);
  }
}

// ---------------------------------------------------------------------------
// Stream whereType extension (Stream lacks Iterable.whereType)
// ---------------------------------------------------------------------------

extension _StreamEventsX on Stream<SignalingModuleEvent> {
  Stream<T> whereType<T extends SignalingModuleEvent>() => where((e) => e is T).cast<T>();
}

// ---------------------------------------------------------------------------
// Shared fake signaling client
// ---------------------------------------------------------------------------

class _FakeSignalingClient extends Fake implements WebtritSignalingClient {
  StateHandshakeHandler? _onStateHandshake;
  EventHandler? _onEvent;
  DisconnectHandler? _onDisconnect;

  bool disconnected = false;
  final List<Request> executed = [];
  Object? executeError;
  Duration? executeDelay;

  @override
  void listen({
    required StateHandshakeHandler onStateHandshake,
    required EventHandler onEvent,
    required ErrorHandler onError,
    required DisconnectHandler onDisconnect,
  }) {
    _onStateHandshake = onStateHandshake;
    _onEvent = onEvent;
    _onDisconnect = onDisconnect;
  }

  @override
  Future<void> disconnect([int? code, String? reason]) async => disconnected = true;

  @override
  Future<void> execute(Request request, [Duration? timeout]) async {
    if (executeDelay != null) await Future<void>.delayed(executeDelay!);
    if (executeError != null) throw executeError!;
    executed.add(request);
  }

  void injectHandshake(StateHandshake h) => _onStateHandshake?.call(h);
  void injectEvent(Event e) => _onEvent?.call(e);
  void injectDisconnect(int? code, String? reason) => _onDisconnect?.call(code, reason);
}

// ---------------------------------------------------------------------------
// Shared handshake fixture
// ---------------------------------------------------------------------------

final _kHandshake = StateHandshake(
  keepaliveInterval: const Duration(seconds: 30),
  timestamp: 1705322000000,
  registration: const Registration(status: RegistrationStatus.registered),
  lines: const [],
  presenceInfos: const [],
  dialogInfos: const [],
  guestLine: null,
);

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

_SignalingClientFactory _fakeFactory(_FakeSignalingClient client) =>
    ({
      required Uri url,
      required String tenantId,
      required String token,
      required Duration connectionTimeout,
      required TrustedCertificates certs,
      required bool force,
    }) async => client;

_SignalingModule _buildModule(_FakeSignalingClient client) => _SignalingModule(
  coreUrl: 'https://example.com',
  tenantId: 'tenant',
  token: 'token',
  trustedCertificates: TrustedCertificates.empty,
  signalingClientFactory: _fakeFactory(client),
);

/// Waits for a specific event type to appear on [stream] with a 2-second timeout.
Future<T> _waitFor<T extends SignalingModuleEvent>(Stream<SignalingModuleEvent> stream) =>
    stream.whereType<T>().first.timeout(const Duration(seconds: 2));

/// Creates a [SignalingHubClient], awaits the sub-ack, and returns it ready
/// for use.
Future<SignalingHubClient> _subscribeClient(String consumerId, {Duration? executeTimeout}) async {
  final client = SignalingHubClient.tryConnect(consumerId, executeTimeout: executeTimeout);
  expect(client, isNotNull, reason: 'Hub must be registered before subscribing');
  final ackFuture = client!.awaitAck(timeout: const Duration(seconds: 2));
  client.start();
  final acked = await ackFuture;
  expect(acked, isTrue, reason: 'Sub-ack must arrive from hub within timeout');
  return client;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  // -------------------------------------------------------------------------
  // Hub registration
  // -------------------------------------------------------------------------

  group('Hub registration', () {
    test('tryConnect returns null after hub.dispose()', () async {
      final fakeClient = _FakeSignalingClient();
      final module = _buildModule(fakeClient);
      final hub = SignalingHub(module);
      hub.start();

      await hub.dispose();
      await module.dispose();

      expect(SignalingHubClient.tryConnect('consumer-2'), isNull);
    });
  });

  // -------------------------------------------------------------------------
  // Subscribe and sub-ack protocol
  // -------------------------------------------------------------------------

  group('Subscribe and sub-ack', () {
    late _FakeSignalingClient fakeClient;
    late _SignalingModule module;
    late SignalingHub hub;

    setUp(() {
      fakeClient = _FakeSignalingClient();
      module = _buildModule(fakeClient);
      hub = SignalingHub(module);
      hub.start();
    });

    tearDown(() async {
      await hub.dispose();
      await module.dispose();
    });

    test('awaitAck() returns false when hub port is stale (no hub running)', () async {
      // Dispose hub so port is gone but we already have the SendPort reference
      // indirectly via a dummy port. We simulate timeout by using an
      // unreachable consumer id on a non-started client.
      final client = SignalingHubClient.tryConnect('ack-test-2')!;
      addTearDown(client.dispose);

      // Do NOT call start() -- ack will never arrive -> timeout returns false.
      final acked = await client.awaitAck(timeout: const Duration(milliseconds: 50));
      expect(acked, isFalse);
    });
  });

  // -------------------------------------------------------------------------
  // Event broadcasting: hub -> subscribed clients
  // -------------------------------------------------------------------------

  group('Event broadcasting', () {
    late _FakeSignalingClient fakeClient;
    late _SignalingModule module;
    late SignalingHub hub;

    setUp(() async {
      fakeClient = _FakeSignalingClient();
      module = _buildModule(fakeClient);
      hub = SignalingHub(module);
      hub.start();
      module.connect();
      await Future<void>.delayed(Duration.zero); // let _connectAsync complete
    });

    tearDown(() async {
      await hub.dispose();
      await module.dispose();
    });

    test(
      'all subscribed clients receive the same broadcast event, and subscribe and unsubscribe independently',
      () async {
        // Subscribe 4 clients, dispose 2 of them, verify remaining 2 still get events.
        final all = await Future.wait([for (var i = 0; i < 4; i++) _subscribeClient('fan-out-$i')]);

        // Drain session-buffer events already delivered to broadcast streams.
        await Future<void>.delayed(Duration.zero);

        final handshakes = all.map((c) => _waitFor<SignalingHandshakeReceived>(c.events)).toList();
        fakeClient.injectHandshake(_kHandshake);

        for (final r in await Future.wait(handshakes)) {
          expect(r.handshake.timestamp, _kHandshake.timestamp);
        }

        // Dispose the first two.
        await all[0].dispose();
        await all[1].dispose();

        final remaining = [all[2], all[3]];
        addTearDown(() => Future.wait(remaining.map((c) => c.dispose())));

        final futures = remaining.map((c) => _waitFor<SignalingProtocolEvent>(c.events)).toList();
        fakeClient.injectEvent(RegisteredEvent());

        for (final r in await Future.wait(futures)) {
          expect(r.event, isA<RegisteredEvent>());
        }
      },
    );
  });

  // -------------------------------------------------------------------------
  // Session buffer replay for late subscribers
  // -------------------------------------------------------------------------

  group('Session buffer replay', () {
    late _FakeSignalingClient fakeClient;
    late _SignalingModule module;
    late SignalingHub hub;

    setUp(() async {
      fakeClient = _FakeSignalingClient();
      module = _buildModule(fakeClient);
      hub = SignalingHub(module);
      hub.start();
      module.connect();
      await Future<void>.delayed(Duration.zero);
    });

    tearDown(() async {
      await hub.dispose();
      await module.dispose();
    });

    test('late subscriber receives full session buffer on connect', () async {
      // Inject handshake before any client subscribes.
      fakeClient.injectHandshake(_kHandshake);
      await Future<void>.delayed(Duration.zero);

      // Late client subscribes after all events have been buffered.
      final client = await _subscribeClient('late-1');
      addTearDown(client.dispose);

      final events = <SignalingModuleEvent>[];
      client.events.listen(events.add);
      await Future<void>.delayed(Duration.zero);

      expect(events.whereType<SignalingConnecting>(), hasLength(1));
      expect(events.whereType<SignalingConnected>(), hasLength(1));
      expect(events.whereType<SignalingHandshakeReceived>(), hasLength(1));
    });

    test('late subscriber sees the answer an earlier one gave to an update', () async {
      fakeClient.injectHandshake(
        StateHandshake(
          keepaliveInterval: const Duration(seconds: 30),
          timestamp: 1705322000000,
          registration: const Registration(status: RegistrationStatus.registered),
          lines: [
            Line(
              callId: 'call-u',
              callLogs: [const CallEventLog(timestamp: 1, callEvent: AcceptedEvent(line: 0, callId: 'call-u'))],
            ),
          ],
          presenceInfos: const [],
          dialogInfos: const [],
          guestLine: null,
        ),
      );
      fakeClient.injectEvent(
        const UpdatingCallEvent(
          line: 0,
          callId: 'call-u',
          caller: 'alice',
          callee: 'bob',
          jsep: {'type': 'offer', 'sdp': 'v=0'},
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final first = await _subscribeClient('answering');
      addTearDown(first.dispose);
      await first
          .execute(
            UpdateRequest(transaction: 'tx-answer', line: 0, callId: 'call-u', jsep: {'type': 'answer', 'sdp': 'v=0'}),
          )
          .timeout(const Duration(seconds: 2));

      // A subscriber that comes later (the app's screen made again while the
      // service kept the socket) reads the session from the replayed handshake.
      final late = await _subscribeClient('late-after-answer');
      addTearDown(late.dispose);
      final events = <SignalingModuleEvent>[];
      late.events.listen(events.add);
      await Future<void>.delayed(Duration.zero);

      final logs = events.whereType<SignalingHandshakeReceived>().single.handshake.lines.single!.callLogs;
      expect(logs.first, isA<CallRequestLog>(), reason: 'the update is answered: it must not be answered again');
      expect(((logs.first as CallRequestLog).callRequest as UpdateRequest).jsep['type'], 'answer');
      expect(logs[1], isA<CallEventLog>().having((l) => l.callEvent, 'event', isA<UpdatingCallEvent>()));
    });

    test('new session clears buffer -- late subscriber sees only new session', () async {
      // Session 1: connect, handshake, then disconnect.
      fakeClient.injectHandshake(_kHandshake);
      fakeClient.injectDisconnect(1000, 'done');
      await Future<void>.delayed(Duration.zero);

      // Session 2: reconnect (module.connect clears buffer internally).
      module.connect();
      await Future<void>.delayed(Duration.zero);

      // Late subscriber joins after session 2 started.
      final client = await _subscribeClient('late-2');
      addTearDown(client.dispose);

      final events = <SignalingModuleEvent>[];
      client.events.listen(events.add);
      await Future<void>.delayed(Duration.zero);

      // Must NOT receive handshake from session 1.
      expect(events.whereType<SignalingHandshakeReceived>(), isEmpty);
      // Must see session 2's SignalingConnecting.
      expect(events.whereType<SignalingConnecting>(), hasLength(1));
    });
  });

  // -------------------------------------------------------------------------
  // Execute routing through hub
  // -------------------------------------------------------------------------

  group('Execute routing', () {
    late _FakeSignalingClient fakeClient;
    late _SignalingModule module;
    late SignalingHub hub;

    setUp(() async {
      fakeClient = _FakeSignalingClient();
      module = _buildModule(fakeClient);
      hub = SignalingHub(module);
      hub.start();
      module.connect();
      await Future<void>.delayed(Duration.zero); // module now connected
    });

    tearDown(() async {
      await hub.dispose();
      await module.dispose();
    });

    test('execute completes successfully and reaches fake signaling client', () async {
      final client = await _subscribeClient('exec-1');
      addTearDown(client.dispose);

      final request = HangupRequest(transaction: 'tx-exec-1', line: 1, callId: 'call-a');
      await client.execute(request).timeout(const Duration(seconds: 2));

      expect(fakeClient.executed, hasLength(1));
    });

    test('10 concurrent execute calls all complete successfully', () async {
      final client = await _subscribeClient('exec-concurrent');
      addTearDown(client.dispose);

      const count = 10;
      final futures = [
        for (var i = 0; i < count; i++)
          client.execute(HangupRequest(transaction: 'tx-concurrent-$i', line: i % 4 + 1, callId: 'call-$i')),
      ];

      await Future.wait(futures).timeout(const Duration(seconds: 5));
      expect(fakeClient.executed, hasLength(count));
    });

    test('execute fails with error when module is not connected', () async {
      // Disconnect the module so signalingClient is null.
      await module.disconnect();

      final client = await _subscribeClient('exec-3');
      addTearDown(client.dispose);

      await expectLater(
        client
            .execute(HangupRequest(transaction: 'tx-exec-3', line: 1, callId: 'call-c'))
            .timeout(const Duration(seconds: 2)),
        throwsA(anything),
      );
    });

    test('pending execute completes with error on client dispose', () async {
      final client = await _subscribeClient('exec-4');

      final executeFuture = client.execute(HangupRequest(transaction: 'tx-exec-4', line: 1, callId: 'call-d'));
      // Attach the expectation synchronously before dispose() so the Future
      // error is handled rather than becoming an unhandled zone error.
      final expectFuture = expectLater(executeFuture, throwsA(anything));
      await client.dispose();
      await expectFuture;
    });
  });

  // -------------------------------------------------------------------------
  // SignalingHubModule as thin wrapper
  // -------------------------------------------------------------------------

  // -------------------------------------------------------------------------
  // Hub execute timeout alignment
  //
  // Uses scaled-down durations so tests run fast while preserving the
  // proportional invariant:
  //   hubExecuteTimeout >= transactionTimeout × (maxRetryCount + 1)
  //
  // transactionTimeout = 50 ms, maxRetryCount = 2
  // full retry cycle   = 50 ms × 3 = 150 ms
  // correct timeout    = 150 ms + 20 ms buffer = 170 ms
  // old (wrong) timeout = 55 ms — just above transactionTimeout, fires mid-retry
  // -------------------------------------------------------------------------

  group('execute timeout alignment —', () {
    // Scaled-down durations for fast execution.
    const transactionTimeout = Duration(milliseconds: 50);
    const maxRetryCount = 2;
    final fullRetryCycle = transactionTimeout * (maxRetryCount + 1); // 150 ms
    final correctHubTimeout = fullRetryCycle + const Duration(milliseconds: 20); // 170 ms
    final incorrectHubTimeout = transactionTimeout + const Duration(milliseconds: 5); // 55 ms

    late _FakeSignalingClient fakeClient;
    late _SignalingModule module;
    late SignalingHub hub;

    setUp(() async {
      fakeClient = _FakeSignalingClient();
      module = _buildModule(fakeClient);
      hub = SignalingHub(module);
      hub.start();
      module.connect();
      await Future<void>.delayed(Duration.zero);
    });

    tearDown(() async {
      fakeClient.executeDelay = null;
      await hub.dispose();
      await module.dispose();
    });

    test(
      'hub timeout fires when background takes longer than executeTimeout, not when it covers the full retry cycle',
      () async {
        fakeClient.executeDelay = incorrectHubTimeout + const Duration(milliseconds: 50);

        final short = await _subscribeClient('exec-align-1', executeTimeout: incorrectHubTimeout);
        addTearDown(short.dispose);

        fakeClient.injectHandshake(_kHandshake);

        await expectLater(
          short.execute(HangupRequest(transaction: 'tx-align-1', line: 0, callId: 'align-1')),
          throwsA(isA<TimeoutException>()),
        );

        // Background responds within the full retry cycle duration.
        fakeClient.executeDelay = fullRetryCycle - const Duration(milliseconds: 10);

        final covering = await _subscribeClient('exec-align-2', executeTimeout: correctHubTimeout);
        addTearDown(covering.dispose);

        await expectLater(
          covering.execute(HangupRequest(transaction: 'tx-align-2', line: 0, callId: 'align-2')),
          completes,
        );
      },
    );
  });
}
