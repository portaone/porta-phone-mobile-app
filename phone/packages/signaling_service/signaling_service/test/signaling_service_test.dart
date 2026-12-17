import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';

import 'package:signaling_service/signaling_service.dart';

// ---------------------------------------------------------------------------
// Fake platform implementation
// ---------------------------------------------------------------------------

class _FakePlatform extends Fake implements SignalingServicePlatform {
  final _eventsController = StreamController<SignalingModuleEvent>.broadcast();

  final List<SignalingServiceConfig> startedConfigs = [];
  final List<SignalingServiceMode> startedModes = [];
  final List<Request> executedRequests = [];
  Object? executeError;
  final List<SignalingServiceMode> updatedModes = [];
  final List<Function> callEventHandles = [];
  final List<SignalingModuleFactory> moduleFactories = [];
  int disconnectCount = 0;
  int disposeCount = 0;
  int stopServiceCount = 0;
  int restoreServiceCount = 0;

  void inject(SignalingModuleEvent event) => _eventsController.add(event);

  @override
  Stream<SignalingModuleEvent> get events => _eventsController.stream;

  @override
  Future<void> start(
    SignalingServiceConfig config, {
    SignalingServiceMode mode = SignalingServiceMode.persistent,
  }) async {
    startedConfigs.add(config);
    startedModes.add(mode);
  }

  @override
  Future<void> execute(Request request) async {
    if (executeError != null) throw executeError!;
    executedRequests.add(request);
  }

  @override
  Future<void> updateMode(SignalingServiceMode mode) async => updatedModes.add(mode);

  @override
  Future<void> setCallEventHandler(Function callback) async => callEventHandles.add(callback);

  @override
  Future<void> setModuleFactory(SignalingModuleFactory factory) async => moduleFactories.add(factory);

  @override
  Future<void> dispose() async {
    disposeCount++;
    // NOT closed -- mirrors real platform singleton that survives logout/login cycles.
  }

  @override
  Future<void> disconnect() async {
    disconnectCount++;
    inject(SignalingDisconnecting());
  }

  @override
  Future<void> stopService() async => stopServiceCount++;

  @override
  Future<void> restoreService() async => restoreServiceCount++;
}

class _VerifiedFakePlatform extends _FakePlatform with MockPlatformInterfaceMixin {}

// ---------------------------------------------------------------------------
// Config fixture
// ---------------------------------------------------------------------------

const _kConfig = SignalingServiceConfig(coreUrl: 'wss://example.com', tenantId: 'tenant', token: 'tok');

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  late _VerifiedFakePlatform platform;

  setUp(() {
    platform = _VerifiedFakePlatform();
    SignalingServicePlatform.instance = platform;
  });

  // -------------------------------------------------------------------------
  // connect() / isConnected
  // -------------------------------------------------------------------------

  group('WebtritSignalingService -- connect()', () {
    test('calls platform.start with the config and the mode from the constructor, persistent by default', () async {
      final service = WebtritSignalingService(config: _kConfig);
      service.connect();
      await Future<void>.delayed(Duration.zero);

      expect(platform.startedConfigs, [_kConfig]);
      expect(platform.startedModes, [SignalingServiceMode.persistent]);
      await service.dispose();

      final pushBound = WebtritSignalingService(config: _kConfig, mode: SignalingServiceMode.pushBound);
      pushBound.connect();
      await Future<void>.delayed(Duration.zero);

      expect(platform.startedModes.last, SignalingServiceMode.pushBound);
      await pushBound.dispose();
    });

    test('connects with the mode updateMode switched to, not the one it was created with', () async {
      // The user switched incoming-call delivery from the persistent socket to
      // push; a reconnect afterwards must not bring the socket service back.
      final service = WebtritSignalingService(config: _kConfig, mode: SignalingServiceMode.persistent);
      service.connect();
      await Future<void>.delayed(Duration.zero);
      platform.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);

      await WebtritSignalingService.updateMode(SignalingServiceMode.pushBound);
      platform.inject(
        SignalingDisconnected(
          code: 1000,
          reason: null,
          knownCode: SignalingDisconnectCode.normalClosure,
          recommendedReconnectDelay: Duration.zero,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      service.connect();
      await Future<void>.delayed(Duration.zero);

      expect(platform.updatedModes, [SignalingServiceMode.pushBound]);
      expect(platform.startedModes, [SignalingServiceMode.persistent, SignalingServiceMode.pushBound]);
      await service.dispose();
    });

    test('a disposed instance leaves the set updateMode switches', () async {
      final before = WebtritSignalingService.liveInstanceCount;
      final service = WebtritSignalingService(config: _kConfig, mode: SignalingServiceMode.persistent);
      expect(WebtritSignalingService.liveInstanceCount, before + 1);

      await service.dispose();

      expect(WebtritSignalingService.liveInstanceCount, before, reason: 'a disposed instance is not held');
      await WebtritSignalingService.updateMode(SignalingServiceMode.pushBound);
      expect(platform.updatedModes, [SignalingServiceMode.pushBound]);
      expect(platform.startedModes, isEmpty);
    });

    test('is idempotent while start is pending', () async {
      final service = WebtritSignalingService(config: _kConfig);
      service.connect();
      service.connect();
      service.connect();
      await Future<void>.delayed(Duration.zero);

      expect(platform.startedConfigs, hasLength(1));
      await service.dispose();
    });

    test('is idempotent while already connected', () async {
      final service = WebtritSignalingService(config: _kConfig);
      service.connect();
      await Future<void>.delayed(Duration.zero);
      platform.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);

      service.connect();
      await Future<void>.delayed(Duration.zero);

      expect(platform.startedConfigs, hasLength(1));
      await service.dispose();
    });

    test('isConnected follows SignalingConnected, SignalingDisconnected and SignalingDisconnecting', () async {
      final service = WebtritSignalingService(config: _kConfig);
      expect(service.isConnected, isFalse);

      platform.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);
      expect(service.isConnected, isTrue);

      platform.inject(
        SignalingDisconnected(
          code: null,
          reason: null,
          knownCode: SignalingDisconnectCode.normalClosure,
          recommendedReconnectDelay: null,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(service.isConnected, isFalse);

      platform.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);
      expect(service.isConnected, isTrue);

      // The platform emits SignalingDisconnecting synchronously inside
      // disconnect() before awaiting the TCP close handshake. Resetting
      // _isConnected here handles the zombie-TCP case where
      // SignalingDisconnected never arrives.
      await service.disconnect();
      await Future<void>.delayed(Duration.zero);
      expect(service.isConnected, isFalse);

      await service.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // execute()
  // -------------------------------------------------------------------------

  group('WebtritSignalingService -- execute()', () {
    test('queues requests when not connected and flushes on connect', () async {
      final service = WebtritSignalingService(config: _kConfig);
      final request = HangupRequest(transaction: 'tx-1', line: 1, callId: 'call-1');

      unawaited(service.execute(request)!);
      expect(platform.executedRequests, isEmpty);

      platform.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);

      expect(platform.executedRequests, [request]);
      await service.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // dispose()
  // -------------------------------------------------------------------------

  group('WebtritSignalingService -- dispose()', () {
    test('fails queued requests on dispose', () async {
      final service = WebtritSignalingService(config: _kConfig);
      final request = HangupRequest(transaction: 'tx-1', line: 1, callId: 'call-1');
      final future = service.execute(request)!;
      // Register the error handler before dispose() calls failAll so the
      // future error is not treated as unhandled.
      final expectation = expectLater(future, throwsA(isA<NotConnectedException>()));

      await service.dispose();
      await expectation;
    });
  });

  // -------------------------------------------------------------------------
  // execute() — ghost state detection (Bug #3 / WT-1403 3rd protection layer)
  //
  // "Ghost state": main-isolate _isConnected=true while the FGS SignalingModule
  // has _client=null. The FGS hub throws NotConnectedException across the
  // isolate boundary; WebtritSignalingService.execute() detects it, resets
  // _isConnected, and calls connect() to recover.
  // -------------------------------------------------------------------------

  group('WebtritSignalingService -- execute() ghost state detection', () {
    // _executeWithRetry retries NotConnectedException up to maxRetryCount (3)
    // times with a 2-second backoff. We use fakeAsync to skip those delays.
    // Total timer budget: 3 retries × 2 s = 6 s → elapse 7 s to be safe.

    test('NotConnectedException resets isConnected, triggers connect() to recover and is rethrown', () {
      fakeAsync((async) {
        final service = WebtritSignalingService(config: _kConfig);
        service.connect();
        async.flushMicrotasks();
        expect(platform.startedConfigs, hasLength(1));

        platform.inject(SignalingConnected());
        async.flushMicrotasks();
        expect(service.isConnected, isTrue);

        platform.executeError = NotConnectedException('ghost state');
        final request = HangupRequest(transaction: 'tx-ghost', line: 1, callId: 'call-ghost');

        Object? caught;
        service
            .execute(request)!
            .then(
              (_) {},
              onError: (Object e, StackTrace _) {
                caught = e;
              },
            );

        async.elapse(const Duration(seconds: 7));

        expect(service.isConnected, isFalse);
        // connect() was called again after ghost state detected
        expect(platform.startedConfigs, hasLength(2));
        expect(caught, isA<NotConnectedException>());

        service.dispose();
        async.flushMicrotasks();
      });
    });

    test('successful execute runs at once and does not trigger reconnect', () async {
      final service = WebtritSignalingService(config: _kConfig);
      service.connect();
      await Future<void>.delayed(Duration.zero);
      platform.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);

      final request = HangupRequest(transaction: 'tx-1', line: 1, callId: 'call-1');
      await service.execute(request)!;

      expect(platform.executedRequests, [request], reason: 'executed at once while connected');
      expect(platform.startedConfigs, hasLength(1));
      await service.dispose();
    });

    test('non-NotConnectedException is rethrown without triggering reconnect', () async {
      final service = WebtritSignalingService(config: _kConfig);
      service.connect();
      await Future<void>.delayed(Duration.zero);
      platform.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);

      platform.executeError = Exception('transport error');
      final request = HangupRequest(transaction: 'tx-1', line: 1, callId: 'call-1');

      await expectLater(service.execute(request)!, throwsA(isA<Exception>()));

      expect(service.isConnected, isTrue);
      expect(platform.startedConfigs, hasLength(1));
      await service.dispose();
    });
  });
}
