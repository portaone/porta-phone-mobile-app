import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:webtrit_phone/widgets/webview/web_view_container.dart';

class MockWebViewController extends Mock implements WebViewController {}

// The strategy debounces connectivity by 300 ms and retries on a periodic timer;
// every case runs on fake time.
void main() {
  group('SoftReloadRecoveryStrategy', () {
    late SoftReloadRecoveryStrategy strategy;
    late List<String> log;
    late StreamController<List<ConnectivityResult>> connectivityStream;
    late WebViewController controller;

    setUpAll(() {
      // WebViewController methods don't take complex args here, but register anyway
      registerFallbackValue(const <String, Object?>{});
    });

    setUp(() {
      log = [];
      connectivityStream = StreamController<List<ConnectivityResult>>();
      controller = MockWebViewController();

      when(() => controller.runJavaScript(any())).thenAnswer((_) async {});
      when(() => controller.reload()).thenAnswer((_) async {});
    });

    tearDown(() async {
      // Dispose via testing helper to avoid touching private members; it cancels
      // the subscription, so closing the stream does not wait on a listener.
      strategy.disposeForTesting();
      await connectivityStream.close();
    });

    // Simulates unstable page: two reload failures, then a success.
    test('Case 2: WiFi, fails twice before success (3 reloads total)', () {
      fakeAsync((async) {
        var succeeded = false;
        int failures = 2;

        strategy = SoftReloadRecoveryStrategy(
          retryDelay: const Duration(milliseconds: 100),
          maxAttempts: 5,
          connectivityStream: connectivityStream.stream,
        );

        when(() => controller.reload()).thenAnswer((_) async {
          log.add('reload');
          if (failures > 0) {
            failures--;
            strategy.onPageLoadFailed();
          } else {
            strategy.onPageLoadSuccess();
            succeeded = true;
          }
        });

        strategy.startMonitoringForTesting(controller);

        connectivityStream.add([ConnectivityResult.wifi]);

        async.elapse(const Duration(seconds: 2));

        expect(succeeded, isTrue);
        expect(log.length, equals(3));
      });
    });

    // Simulates device staying offline: no retries should happen.
    test('Case 3: No WiFi - should not retry at all', () {
      fakeAsync((async) {
        strategy = SoftReloadRecoveryStrategy(
          retryDelay: const Duration(milliseconds: 80),
          maxAttempts: 5,
          connectivityStream: connectivityStream.stream,
        );

        strategy.startMonitoringForTesting(controller);

        connectivityStream.add([ConnectivityResult.none]);

        async.elapse(const Duration(milliseconds: 350));

        verifyNever(() => controller.reload());
        expect(log, isEmpty);
      });
    });

    // Simulates successful load once. After disconnect + reconnect,
    // strategy should not trigger additional reloads.
    test('Case 4: WiFi -> first success -> drop -> reconnect -> should NOT retry again', () {
      fakeAsync((async) {
        int reloads = 0;
        var firstSuccess = false;

        strategy = SoftReloadRecoveryStrategy(
          retryDelay: const Duration(milliseconds: 100),
          maxAttempts: 10,
          connectivityStream: connectivityStream.stream,
        );

        when(() => controller.reload()).thenAnswer((_) async {
          reloads++;
          log.add('reload');
          if (!firstSuccess) {
            strategy.onPageLoadSuccess();
            firstSuccess = true;
          }
        });

        strategy.startMonitoringForTesting(controller);

        // Go online -> one reload -> success
        connectivityStream.add([ConnectivityResult.wifi]);
        async.elapse(const Duration(seconds: 1));
        expect(firstSuccess, isTrue);

        // Go offline then online again - should not trigger more reloads
        connectivityStream.add([ConnectivityResult.none]);
        async.elapse(const Duration(milliseconds: 200));
        connectivityStream.add([ConnectivityResult.wifi]);
        async.elapse(const Duration(milliseconds: 400));

        expect(reloads, equals(1));
        expect(log, equals(['reload']));
      });
    });

    // Simulates permanent failure: reload attempts reach maxAttempts and stop.
    test('Case 5: Max attempts reached - retries stop', () {
      fakeAsync((async) {
        strategy = SoftReloadRecoveryStrategy(
          retryDelay: const Duration(milliseconds: 100),
          maxAttempts: 3,
          connectivityStream: connectivityStream.stream,
        );

        int reloads = 0;

        when(() => controller.reload()).thenAnswer((_) async {
          reloads++;
          log.add('reload');
          strategy.onPageLoadFailed();
        });

        strategy.startMonitoringForTesting(controller);

        connectivityStream.add([ConnectivityResult.wifi]);

        // ~ debounce (300ms) + 3 attempts * 100ms + buffer
        async.elapse(const Duration(milliseconds: 800));

        expect(reloads, equals(3));
        expect(log.length, equals(3));
      });
    });

    // Simulates calling startMonitoring twice: only the first controller should be used.
    // The single successful reload of the first controller also covers WiFi that
    // loads at once.
    test('Case 6: Multiple startMonitoring calls are ignored after the first', () {
      fakeAsync((async) {
        int reloadCount = 0;

        strategy = SoftReloadRecoveryStrategy(
          retryDelay: const Duration(milliseconds: 100),
          maxAttempts: 5,
          connectivityStream: connectivityStream.stream,
        );

        final firstController = MockWebViewController();
        when(() => firstController.reload()).thenAnswer((_) async {
          reloadCount++;
          strategy.onPageLoadSuccess();
        });

        final secondController = MockWebViewController();
        when(() => secondController.reload()).thenAnswer((_) async {
          log.add('should-not-be-called');
        });

        strategy.startMonitoringForTesting(firstController);

        // This should be ignored
        strategy.startMonitoringForTesting(secondController);

        connectivityStream.add([ConnectivityResult.wifi]);

        async.elapse(const Duration(seconds: 1));

        expect(reloadCount, equals(1));
        expect(log, isNot(contains('should-not-be-called')));
      });
    });

    // Simulates first success, then later an explicit page failure.
    // After failure, retries should resume and eventually succeed again.
    test('Case 7: After initial success, explicit failure re-enables retries', () {
      fakeAsync((async) {
        int reloads = 0;

        strategy = SoftReloadRecoveryStrategy(
          retryDelay: const Duration(milliseconds: 80),
          maxAttempts: 5,
          connectivityStream: connectivityStream.stream,
        );

        when(() => controller.reload()).thenAnswer((_) async {
          reloads++;
          log.add('reload:$reloads');

          if (reloads <= 2) {
            strategy.onPageLoadSuccess();
          } else {
            strategy.onPageLoadFailed();
          }
        });

        strategy.startMonitoringForTesting(controller);

        connectivityStream.add([ConnectivityResult.wifi]);
        async.elapse(const Duration(seconds: 2));
        expect(reloads, 1);

        strategy.onPageLoadFailed();

        async.elapse(const Duration(seconds: 2));

        expect(reloads, greaterThanOrEqualTo(2));
        expect(log, containsAllInOrder(['reload:1', 'reload:2']));
      });
    });
  });
}
