import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';

import 'package:signaling_service_android/src/fgs/hub/signaling_hub_client.dart';
import 'package:signaling_service_android/src/fgs/hub/signaling_hub_module.dart';

// ---------------------------------------------------------------------------
// Fake hub client
// ---------------------------------------------------------------------------

class _FakeHubClient extends Fake implements SignalingHubClient {
  final _controller = StreamController<SignalingModuleEvent>.broadcast();

  bool started = false;
  bool disposed = false;
  bool connectSent = false;
  bool disconnectSent = false;
  final List<Request> executedRequests = [];

  @override
  String get consumerId => 'fake-consumer';

  @override
  Stream<SignalingModuleEvent> get events => _controller.stream;

  @override
  void start() => started = true;

  @override
  void sendConnect() => connectSent = true;

  @override
  void sendDisconnect() => disconnectSent = true;

  @override
  Future<void> execute(Request request) async {
    executedRequests.add(request);
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
    disposed = true;
  }

  void inject(SignalingModuleEvent event) => _controller.add(event);
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  test('isConnected follows the hub events, and execute is refused once disconnected', () async {
    final disconnected = SignalingDisconnected(
      code: 1000,
      reason: null,
      knownCode: SignalingDisconnectCode.normalClosure,
      recommendedReconnectDelay: const Duration(seconds: 3),
    );
    final failed = SignalingConnectionFailed(
      error: Exception('timeout'),
      isRepeated: false,
      recommendedReconnectDelay: const Duration(seconds: 3),
    );

    for (final ending in <SignalingModuleEvent>[disconnected, failed]) {
      final hub = _FakeHubClient();
      final module = SignalingHubModule(hub);
      addTearDown(module.dispose);

      expect(module.isConnected, isFalse, reason: 'before any events arrive');

      hub.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);
      expect(module.isConnected, isTrue);

      hub.inject(ending);
      await Future<void>.delayed(Duration.zero);
      expect(module.isConnected, isFalse, reason: '$ending');

      final result = module.execute(HangupRequest(transaction: 'tx-3', line: 1, callId: 'call-1'));
      expect(result, isNull);
      expect(hub.executedRequests, isEmpty);
    }
  });

  group('SignalingHubModule -- execute()', () {
    test('returns null when not connected', () async {
      final hub = _FakeHubClient();
      final module = SignalingHubModule(hub);
      addTearDown(module.dispose);

      final result = module.execute(HangupRequest(transaction: 'tx-1', line: 1, callId: 'call-1'));
      expect(result, isNull);
    });

    test('routes request to hub client when connected', () async {
      final hub = _FakeHubClient();
      final module = SignalingHubModule(hub);
      addTearDown(module.dispose);

      hub.inject(SignalingConnected());
      await Future<void>.delayed(Duration.zero);

      final request = HangupRequest(transaction: 'tx-2', line: 1, callId: 'call-1');
      await module.execute(request);

      expect(hub.executedRequests, hasLength(1));
      expect(hub.executedRequests[0], same(request));
    });
  });
}
