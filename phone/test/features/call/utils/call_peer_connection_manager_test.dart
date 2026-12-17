import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:webtrit_phone/features/call/utils/utils.dart';

class MockPeerConnectionFactory extends Mock implements PeerConnectionFactory {}

class MockRTCPeerConnection extends Mock implements RTCPeerConnection {}

void main() {
  late CallPeerConnectionManager manager;
  late MockPeerConnectionFactory mockFactory;
  late MockRTCPeerConnection mockPC;

  const kTestUuid = 'test-call-uuid';
  const kShortTimeout = Duration(milliseconds: 50);

  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() {
    mockFactory = MockPeerConnectionFactory();
    mockPC = MockRTCPeerConnection();

    when(() => mockFactory.create()).thenAnswer((_) async => mockPC);
    when(() => mockPC.close()).thenAnswer((_) async {});

    manager = CallPeerConnectionManager(factory: mockFactory, retrieveTimeout: kShortTimeout);
  });

  group('CallPeerConnectionManager (Basic)', () {
    test('add() creates a completer but does not complete it yet', () async {
      manager.add(kTestUuid);
      final result = await manager.retrieve(kTestUuid, allowWaiting: false);
      expect(result, isNull);
    });

    test('retrieve() throws TimeoutException if not completed in time', () async {
      manager.add(kTestUuid);
      expect(manager.retrieve(kTestUuid), throwsA(isA<TimeoutException>()));
    });

    test('retrieve() returns immediately if already completed', () async {
      manager.add(kTestUuid);
      manager.complete(kTestUuid, mockPC);
      final result = await manager.retrieve(kTestUuid);
      expect(result, equals(mockPC));
    });

    test('disposePeerConnection() closes PC and handles uncompleted completer', () async {
      manager.add(kTestUuid);
      manager.complete(kTestUuid, mockPC);
      await manager.disposePeerConnection(kTestUuid);
      verify(() => mockPC.close()).called(1);
      final result = await manager.retrieve(kTestUuid);
      expect(result, isNull);
    });

    test('dispose() closes all connections', () async {
      const uuid1 = 'uuid-1';
      const uuid2 = 'uuid-2';
      final mockPC2 = MockRTCPeerConnection();
      when(() => mockPC2.close()).thenAnswer((_) async {});

      manager.add(uuid1);
      manager.complete(uuid1, mockPC);
      manager.add(uuid2);
      manager.complete(uuid2, mockPC2);

      await manager.dispose();
      verify(() => mockPC.close()).called(1);
      verify(() => mockPC2.close()).called(1);
    });
  });

  group('Bloc Specific Scenarios', () {
    test('completeError() completes pending call with error (Handshake cleanup)', () async {
      // Scenario: _onSignalingStateHandshake detects a "ghost" call that is not in lines.
      // It calls completeError to kill the pending wait.
      manager.add(kTestUuid);

      final exception = Exception('Request Terminated');
      manager.completeError(kTestUuid, exception);

      expect(manager.retrieve(kTestUuid), throwsA(equals(exception)));
    });

    test('completeError() does NOT affect already active calls (Handshake safety)', () async {
      // Scenario: _onSignalingStateHandshake runs while a valid active call exists.
      // The active connection must be preserved.
      manager.add(kTestUuid);
      manager.complete(kTestUuid, mockPC); // Call is active

      final exception = Exception('Should be ignored');
      manager.completeError(kTestUuid, exception);

      // Should still return the valid PC, not the error
      expect(await manager.retrieve(kTestUuid), equals(mockPC));
    });

    test('Race Condition: complete() called after disposePeerConnection()', () async {
      // Scenario: performStarted initiates creation (async). User hangs up immediately (dispose called).
      // Then creation finishes and tries to call complete().
      manager.add(kTestUuid);

      // User hangs up -> Dispose triggers StateError on waiters
      final pendingFuture = manager.retrieve(kTestUuid);
      expect(pendingFuture, throwsA(isA<StateError>()));
      await manager.disposePeerConnection(kTestUuid);

      // Factory finishes later and calls complete
      manager.complete(kTestUuid, mockPC);

      // Verify that retrieve returns null (because it was removed) and no crash occurred
      final result = await manager.retrieve(kTestUuid);
      expect(result, isNull);
    });

    test('Race Condition: completeError() called after disposePeerConnection()', () async {
      // Scenario: Similar to above, but creation failed after hangup.
      manager.add(kTestUuid);

      // Dispose
      final pendingFuture = manager.retrieve(kTestUuid);
      expect(pendingFuture, throwsA(isA<StateError>()));
      await manager.disposePeerConnection(kTestUuid);

      // Late error report
      manager.completeError(kTestUuid, Exception('Late error'));

      // Should be clean
      expect(await manager.retrieve(kTestUuid), isNull);
    });

    test('Ignored dispose: disposePeerConnection() safe to call multiple times', () async {
      // Scenario: Cleanup might be triggered in onChange AND in event handler.
      manager.add(kTestUuid);
      manager.complete(kTestUuid, mockPC);

      await manager.disposePeerConnection(kTestUuid);
      await manager.disposePeerConnection(kTestUuid); // Second call

      verify(() => mockPC.close()).called(1);
    });
  });

  group('Disposal Barrier & Timeout Scenarios', () {
    test('createPeerConnection() waits for pending disposal (Barrier)', () async {
      // Setup active call manually to simulate existing state
      manager.add(kTestUuid);
      manager.complete(kTestUuid, mockPC);

      // Control when pc.close() finishes
      final closeCompleter = Completer<void>();
      when(() => mockPC.close()).thenAnswer((_) => closeCompleter.future);

      // Start disposal -> this will "hang" until closeCompleter is completed
      final disposeFuture = manager.disposePeerConnection(kTestUuid);

      // Try to create NEW connection immediately
      // It should NOT complete yet because disposal is still pending
      bool createCompleted = false;
      final createFuture = manager
          .createPeerConnection(kTestUuid, observer: const PeerConnectionObserver())
          .whenComplete(() => createCompleted = true);

      // Allow microtasks to propagate
      await Future.delayed(Duration.zero);
      expect(createCompleted, isFalse, reason: 'Should wait for disposal to finish');

      // Finish disposal
      closeCompleter.complete();
      await disposeFuture;

      // Now creation should proceed
      await createFuture;
      expect(createCompleted, isTrue);

      // Verify factory called ONCE (only for the new creation)
      verify(() => mockFactory.create()).called(1);

      // Verify the old connection was explicitly closed
      verify(() => mockPC.close()).called(1);
    });

    test('dispose() returns even if pc.close() hangs (Safety Timeout)', () async {
      const disposalTimeout = Duration(milliseconds: 100);
      manager = CallPeerConnectionManager(
        factory: mockFactory,
        retrieveTimeout: kShortTimeout,
        disposalTimeout: disposalTimeout,
      );
      manager.add(kTestUuid);
      manager.complete(kTestUuid, mockPC);

      // Mock close() that NEVER completes
      when(() => mockPC.close()).thenAnswer((_) => Completer<void>().future);

      final stopwatch = Stopwatch()..start();

      // It waits the disposal timeout, but importantly, it MUST complete.
      await manager.dispose();

      stopwatch.stop();

      expect(stopwatch.elapsed, greaterThanOrEqualTo(disposalTimeout));
      expect(stopwatch.elapsedMilliseconds, lessThan(2000));
    });
  });
}
