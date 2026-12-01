import 'dart:async';
import 'dart:ui';

// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/services/services.dart';

import '../mocks/fake_app_lifecycle.dart';
import '../mocks/fake_connectivity_service.dart';
import '../mocks/mock_refreshable_repository.dart';

void main() {
  // For this file's tests only: the root level is global and outlives the file.
  final previousLevel = Logger.root.level;
  setUpAll(() => Logger.root.level = Level.OFF);
  tearDownAll(() => Logger.root.level = previousLevel);

  group('PollingService', () {
    late FakeConnectivityService connectivity;
    late FakeAppLifecycle lifecycle;
    late PollingService service;

    setUp(() {
      connectivity = FakeConnectivityService();
      lifecycle = FakeAppLifecycle();
    });

    tearDown(() async {
      await service.dispose();
      connectivity.dispose();
    });

    // Ensures a leading refresh is executed immediately on startup
    // when the app is already connected to the network.
    test('leading refresh on boot when already connected', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(
            leadingRefreshRequiresVerify: true,
            verifyReachabilityOnTick: true,
            reachabilityTtl: Duration(seconds: 30),
          ),
        );

        async.flushMicrotasks();

        expect(task.callCount, 1, reason: 'Leading refresh should execute at startup');
      });
    });

    // Verifies that refresh is triggered periodically while
    // the network connectivity remains true.
    test('periodic refresh ticks with connectivity true', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 5))],
        );

        async.flushMicrotasks();
        expect(task.callCount, 1);

        async.elapse(const Duration(seconds: 5, milliseconds: 600));
        expect(task.callCount, 2);

        async.elapse(const Duration(seconds: 5, milliseconds: 600));
        expect(task.callCount, 3);
      });
    });

    // A service built while the app is out of sight - Android can start the
    // activity under the lock screen and stop it before the shell is built,
    // so no lifecycle change ever arrives - takes that from the source and
    // stays quiet until the app comes to the front.
    for (final initial in [AppLifecycleState.paused, AppLifecycleState.hidden, null]) {
      test('created while not in front ($initial) does not poll until in front', () {
        fakeAsync((async) {
          connectivity.setConnected(true);
          lifecycle = FakeAppLifecycle(initial: initial);

          final task = MockRefreshableRepository();
          service = PollingService(
            connectivityService: connectivity,
            appLifecycle: lifecycle,
            registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 5))],
            options: const PollingOptions(jitterRatio: 0),
          );

          async.flushMicrotasks();
          async.elapse(const Duration(minutes: 1));
          expect(task.callCount, 0, reason: 'Nothing may be polled while the app is not in front');

          lifecycle.current = AppLifecycleState.resumed;
          async.flushMicrotasks();
          expect(task.callCount, 1, reason: 'Coming to the front runs the leading refresh');

          async.elapse(const Duration(seconds: 5, milliseconds: 100));
          expect(task.callCount, 2);
        });
      });
    }

    // Confirms that polling pauses when app goes to background
    // and resumes (with a leading refresh) when the app is resumed.
    test('pauses in background and resumes with leading refresh', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 5))],
          options: const PollingOptions(pauseInBackground: true),
        );

        async.flushMicrotasks();
        expect(task.callCount, 1);

        lifecycle.current = AppLifecycleState.paused;
        async.elapse(const Duration(seconds: 10));
        expect(task.callCount, 1, reason: 'No refreshes should happen while in background');

        lifecycle.current = AppLifecycleState.resumed;
        async.flushMicrotasks();
        expect(task.callCount, 2, reason: 'Leading refresh should happen on resume');

        async.elapse(const Duration(seconds: 5, milliseconds: 600));
        expect(task.callCount, 3);
      });
    });

    // Regression: a connectivity event that arrives while the boot probe is
    // still in flight must not lead to a doubled leading cycle.
    test('connectivity event during the boot probe yields one leading cycle', () {
      fakeAsync((async) {
        connectivity = FakeConnectivityService(initialConnected: true)..nextCheckDelay = const Duration(seconds: 1);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(jitterRatio: 0),
        );

        async.flushMicrotasks();
        expect(task.callCount, 0, reason: 'boot probe is still in flight');

        // The OS reports connectivity before the probe resolves.
        connectivity.setConnected(true);
        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'the connectivity event runs the leading cycle');

        // The probe resolves late with the same state: no second cycle.
        async.elapse(const Duration(seconds: 1));
        expect(task.callCount, 1, reason: 'the late boot probe must not repeat the leading cycle');

        async.elapse(const Duration(seconds: 10, milliseconds: 100));
        expect(task.callCount, 2, reason: 'periodic polling continues normally');
      });
    });

    // Regression: an offline event during the boot probe stops polling and a
    // probe resolving with the same offline state must not bring it up.
    test('offline event during the boot probe keeps polling off', () {
      fakeAsync((async) {
        connectivity = FakeConnectivityService(initialConnected: true)..nextCheckDelay = const Duration(seconds: 1);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(jitterRatio: 0),
        );

        async.flushMicrotasks();

        // The device goes offline while the probe is still in flight.
        connectivity.setConnected(false);
        async.flushMicrotasks();
        expect(task.callCount, 0);

        async.elapse(const Duration(minutes: 2));
        expect(task.callCount, 0, reason: 'polling must not start while offline');
        expect(connectivity.checkCalls, 1, reason: 'no timers means no further reachability checks');
      });
    });

    // Regression: a transiently wrong offline event during the boot probe
    // must not permanently disable polling - the probe that completes later
    // carries fresher evidence and must win.
    test('boot probe completing after a false offline event restores polling', () {
      fakeAsync((async) {
        connectivity = FakeConnectivityService(initialConnected: true)..nextCheckDelay = const Duration(seconds: 1);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(jitterRatio: 0),
        );

        async.flushMicrotasks();

        // A transport handoff pushes a wrong offline event while the network
        // is actually fine and the boot probe is still in flight.
        connectivity.emitConnectivityEvent(false);
        async.flushMicrotasks();
        expect(task.callCount, 0);

        // The boot probe completes and reports the network is up.
        async.elapse(const Duration(seconds: 1));
        expect(task.callCount, 1, reason: 'the completed probe must restore polling');

        async.elapse(const Duration(seconds: 10, milliseconds: 100));
        expect(task.callCount, 2, reason: 'periodic polling runs after recovery');
      });
    });

    // Regression: a repeated same-state connectivity event (typical duplicate
    // OS callback) must not run another leading cycle.
    test('duplicate online event after boot does not repeat the leading cycle', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(jitterRatio: 0),
        );

        async.flushMicrotasks();
        expect(task.callCount, 1);

        connectivity.emitConnectivityEvent(true);
        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'a same-state event must not trigger another refresh');

        async.elapse(const Duration(seconds: 10, milliseconds: 100));
        expect(task.callCount, 2, reason: 'periodic cadence is unaffected');
      });
    });

    // Regression: a reachability probe that resolves after the connectivity
    // state changed must not overwrite the fresher cached value.
    test('stale reachability probe does not poison the TTL cache', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(jitterRatio: 0, reachabilityTtl: Duration(seconds: 15)),
        );

        async.flushMicrotasks();
        expect(task.callCount, 1);

        // The tick at ~20s finds the cache expired and has to probe; make
        // that probe slow and stale: it will report offline from a dying link.
        async.elapse(const Duration(seconds: 15));
        connectivity.nextCheckDelay = const Duration(seconds: 2);
        connectivity.nextCheckResult = false;
        async.elapse(const Duration(seconds: 5, milliseconds: 100));
        final callsBeforeFlap = task.callCount;

        // While that probe is in flight the network flaps down and up.
        connectivity.setConnected(false);
        async.flushMicrotasks();
        connectivity.setConnected(true);
        async.flushMicrotasks();
        expect(task.callCount, callsBeforeFlap + 1, reason: 'the reconnect leading cycle refreshes');

        // The stale probe resolves with false: it must not overwrite the
        // fresh online state, so the next tick still refreshes from cache.
        async.elapse(const Duration(seconds: 12));
        expect(
          task.callCount,
          callsBeforeFlap + 2,
          reason: 'the tick after the flap must refresh from the fresh cache, not the stale probe result',
        );
      });
    });

    // Regression: backgrounding while a refresh is still in flight must not
    // let the resume leading cycle start an overlapping refresh of the same
    // listener.
    test('resume during an in-flight refresh does not overlap it', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository(workTime: const Duration(seconds: 5));
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(jitterRatio: 0),
        );

        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'leading refresh starts and stays in flight');

        async.elapse(const Duration(seconds: 1));
        lifecycle.current = AppLifecycleState.paused;
        lifecycle.current = AppLifecycleState.resumed;
        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'the in-flight refresh must not be overlapped on resume');

        async.elapse(const Duration(seconds: 30));
        expect(task.callCount, greaterThanOrEqualTo(2), reason: 'polling continues after the refresh completes');
      });
    });

    // Ensures that checkConnection() calls are cached during the TTL period
    // and only re-executed after the TTL expires.
    test('reachability TTL caches checkConnection calls', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 3))],
          options: const PollingOptions(
            verifyReachabilityOnTick: true,
            reachabilityTtl: Duration(seconds: 10),
            jitterRatio: 0,
          ),
        );

        async.flushMicrotasks();
        final initialCalls = connectivity.checkCalls;
        expect(task.callCount, 1);

        async.elapse(const Duration(seconds: 9));
        expect(task.callCount, greaterThanOrEqualTo(2));
        expect(connectivity.checkCalls, initialCalls, reason: 'Within TTL no new checkConnection() calls expected');

        async.elapse(const Duration(seconds: 3, milliseconds: 1));
        expect(
          connectivity.checkCalls,
          greaterThan(initialCalls),
          reason: 'After TTL expiry a new checkConnection() should occur',
        );
      });
    });

    // Validates that re-registering a listener with a new interval
    // updates the schedule and uses the new cadence.
    test('interval change restarts scheduling with new cadence', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 8))],
        );

        async.flushMicrotasks();
        expect(task.callCount, 1);

        service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 3)));

        async.elapse(const Duration(seconds: 3, milliseconds: 600));
        expect(task.callCount, 2);

        async.elapse(const Duration(seconds: 3, milliseconds: 600));
        expect(task.callCount, 3);
      });
    });

    test('register returns the same stable handle for the same listener', () {
      fakeAsync((async) {
        final task = MockRefreshableRepository();
        service = PollingService(connectivityService: connectivity, appLifecycle: lifecycle);

        final first = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 8)));
        final second = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 3)));

        expect(identical(first, second), isTrue);
        expect(first.isRegistered, isTrue);
        expect(first.state.phase, PollingTaskPhase.idle);
      });
    });

    test('registering while online runs a leading refresh for the new task', () {
      fakeAsync((async) {
        connectivity.setConnected(true);
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        async.flushMicrotasks();

        final task = MockRefreshableRepository();
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));
        async.flushMicrotasks();

        expect(task.callCount, 1);
        expect(handle.state.phase, PollingTaskPhase.succeeded);
      });
    });

    test('offline boot publishes a replaying waiting-for-connectivity state', () {
      fakeAsync((async) {
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final task = MockRefreshableRepository();
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        async.flushMicrotasks();

        expect(task.callCount, 0);
        expect(handle.state.phase, PollingTaskPhase.waitingForConnectivity);

        final lateStates = <PollingTaskState>[];
        final lateSubscription = handle.states.listen(lateStates.add);
        async.flushMicrotasks();
        expect(lateStates.single.phase, PollingTaskPhase.waitingForConnectivity);
        unawaited(lateSubscription.cancel());
      });
    });

    test('an offline transition publishes waiting for connectivity after success', () {
      fakeAsync((async) {
        connectivity.setConnected(true);
        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 10))],
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));
        async.flushMicrotasks();
        expect(handle.state.phase, PollingTaskPhase.succeeded);

        connectivity.setConnected(false);
        async.flushMicrotasks();

        expect(handle.state.phase, PollingTaskPhase.waitingForConnectivity);
        expect(handle.state.lastSuccessAt, isNotNull);
      });
    });

    test('handle replays state and joins an in-flight manual refresh', () {
      fakeAsync((async) {
        final task = MockRefreshableRepository(workTime: const Duration(seconds: 5));
        service = PollingService(connectivityService: connectivity, appLifecycle: lifecycle);
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        final initialStates = <PollingTaskState>[];
        final initialSubscription = handle.states.listen(initialStates.add);
        async.flushMicrotasks();
        expect(initialStates.map((state) => state.phase), [
          PollingTaskPhase.idle,
          PollingTaskPhase.waitingForConnectivity,
        ]);

        var firstCompleted = false;
        var secondCompleted = false;
        unawaited(handle.runNow().then((_) => firstCompleted = true));
        unawaited(handle.runNow().then((_) => secondCompleted = true));
        async.flushMicrotasks();

        expect(task.callCount, 1, reason: 'both callers must join the same refresh cycle');
        expect(handle.state.phase, PollingTaskPhase.running);

        final lateStates = <PollingTaskState>[];
        final lateSubscription = handle.states.listen(lateStates.add);
        async.flushMicrotasks();
        expect(lateStates.single.phase, PollingTaskPhase.running, reason: 'the current state must be replayed');

        async.elapse(const Duration(seconds: 5));
        expect(firstCompleted, isTrue);
        expect(secondCompleted, isTrue);
        expect(handle.state.phase, PollingTaskPhase.succeeded);
        expect(handle.state.lastSuccessAt, isNotNull);

        unawaited(initialSubscription.cancel());
        unawaited(lateSubscription.cancel());
      });
    });

    test('manual refresh shifts the next periodic tick by a full interval', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'leading refresh');

        async.elapse(const Duration(seconds: 4));
        unawaited(handle.runNow());
        async.flushMicrotasks();
        expect(task.callCount, 2, reason: 'manual refresh');

        async.elapse(const Duration(seconds: 9, milliseconds: 999));
        expect(task.callCount, 2, reason: 'the old periodic deadline must be invalidated');

        async.elapse(const Duration(milliseconds: 2));
        expect(task.callCount, 3, reason: 'the new cadence starts after the manual cycle');
      });
    });

    test('manual failure is surfaced without increasing scheduled backoff', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'leading refresh succeeds');

        task.failTimes = 1;
        Object? reportedError;
        Object? joinedError;
        unawaited(
          handle.runNow().then<void>(
            (_) {},
            onError: (Object error, StackTrace _) {
              reportedError = error;
            },
          ),
        );
        unawaited(
          handle.runNow().then<void>(
            (_) {},
            onError: (Object error, StackTrace _) {
              joinedError = error;
            },
          ),
        );
        async.flushMicrotasks();

        expect(task.callCount, 2, reason: 'the second caller must join the failing cycle');
        expect(reportedError, isA<StateError>());
        expect(joinedError, same(reportedError));
        expect(handle.state.phase, PollingTaskPhase.failed);
        expect(handle.state.error, same(reportedError));

        async.elapse(const Duration(seconds: 1, milliseconds: 1));
        expect(task.callCount, 3, reason: 'manual failure must not double the scheduled delay');
      });
    });

    test('manual caller joining a scheduled failure receives it and keeps scheduled backoff', () {
      fakeAsync((async) {
        final task = _ControlledRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 1)));
        async.flushMicrotasks();

        connectivity.setConnected(true);
        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'the leading scheduled cycle is in flight');

        Object? reportedError;
        unawaited(
          handle.runNow().then<void>(
            (_) {},
            onError: (Object error, StackTrace _) {
              reportedError = error;
            },
          ),
        );

        final scheduledError = StateError('scheduled failure');
        task.fail(scheduledError);
        async.flushMicrotasks();

        expect(task.callCount, 1, reason: 'the manual caller must join instead of invoking refresh again');
        expect(reportedError, same(scheduledError));
        expect(handle.state.error, same(scheduledError));

        task.prepareNextCycle();
        async.elapse(const Duration(seconds: 1, milliseconds: 999));
        expect(task.callCount, 1, reason: 'the scheduled failure must apply exponential backoff');

        async.elapse(const Duration(milliseconds: 2));
        expect(task.callCount, 2);
      });
    });

    test('failure preserves the original error and stack trace', () {
      fakeAsync((async) {
        final error = StateError('refresh failed');
        final stackTrace = StackTrace.fromString('refresh stack');
        final task = _RefreshContractRepository()..failNext(error, stackTrace);
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 1)));

        Object? reportedError;
        StackTrace? reportedStackTrace;
        unawaited(
          handle.runNow().then<void>(
            (_) {},
            onError: (Object caughtError, StackTrace caughtStackTrace) {
              reportedError = caughtError;
              reportedStackTrace = caughtStackTrace;
            },
          ),
        );
        async.flushMicrotasks();

        expect(reportedError, same(error));
        expect(reportedStackTrace, same(stackTrace));
        expect(handle.state.phase, PollingTaskPhase.failed);
        expect(handle.state.error, same(error));
        expect(handle.state.stackTrace, same(stackTrace));
      });
    });

    test('manual refresh invalidates a periodic tick waiting on reachability', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0, reachabilityTtl: Duration(seconds: 1)),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        async.flushMicrotasks();
        expect(task.callCount, 1);

        connectivity.nextCheckDelay = const Duration(seconds: 5);
        async.elapse(const Duration(seconds: 10));
        async.elapse(const Duration(seconds: 1));

        unawaited(handle.runNow());
        async.flushMicrotasks();
        expect(task.callCount, 2);

        async.elapse(const Duration(seconds: 4));
        expect(task.callCount, 2, reason: 'the stale reachability result must not run another refresh');

        async.elapse(const Duration(seconds: 6, milliseconds: 1));
        expect(task.callCount, 3, reason: 'polling resumes from the manual cycle cadence');
      });
    });

    test('resume skips a task refreshed successfully by a recent manual cycle', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(pauseInBackground: true, jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1);

        unawaited(handle.runNow());
        async.flushMicrotasks();
        expect(task.callCount, 2);

        lifecycle.current = AppLifecycleState.paused;
        lifecycle.current = AppLifecycleState.resumed;
        async.flushMicrotasks();
        expect(task.callCount, 2, reason: 'a successful manual cycle provides freshness for resume');
      });
    });

    test('deferred invalidation runs at its deadline and resets periodic cadence', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'leading refresh');

        handle.invalidate(after: const Duration(seconds: 3));
        async.elapse(const Duration(seconds: 2, milliseconds: 999));
        expect(task.callCount, 1, reason: 'invalidation must not run before its deadline');

        async.elapse(const Duration(milliseconds: 1));
        expect(task.callCount, 2, reason: 'invalidation runs at its deadline');

        async.elapse(const Duration(seconds: 9, milliseconds: 999));
        expect(task.callCount, 2, reason: 'the old periodic deadline must be invalidated');

        async.elapse(const Duration(milliseconds: 1));
        expect(task.callCount, 3, reason: 'periodic cadence restarts after the invalidated cycle');
      });
    });

    test('repeated invalidations use the latest trailing-edge deadline', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1);

        handle.invalidate(after: const Duration(seconds: 2));
        async.elapse(const Duration(seconds: 1));
        handle.invalidate(after: const Duration(seconds: 2));

        async.elapse(const Duration(seconds: 1, milliseconds: 999));
        expect(task.callCount, 1, reason: 'the replaced deadline must not run');

        async.elapse(const Duration(milliseconds: 1));
        expect(task.callCount, 2, reason: 'only the latest deadline runs');
      });
    });

    test('a replaced invalidation ignores its stale reachability continuation', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0, reachabilityTtl: Duration(seconds: 1)),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1);
        async.elapse(const Duration(seconds: 2));

        connectivity.nextCheckDelay = const Duration(seconds: 5);
        handle.invalidate();
        async.flushMicrotasks();

        async.elapse(const Duration(seconds: 1));
        handle.invalidate(after: const Duration(seconds: 10));

        async.elapse(const Duration(seconds: 4));
        expect(task.callCount, 1, reason: 'the stale reachability result must not run the replaced invalidation');

        async.elapse(const Duration(seconds: 5, milliseconds: 999));
        expect(task.callCount, 1, reason: 'the replacement must wait for its own deadline');

        async.elapse(const Duration(milliseconds: 1));
        expect(task.callCount, 2);
      });
    });

    test('invalidation queues a trailing cycle behind work that started earlier', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository(workTime: const Duration(seconds: 5));
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'leading cycle is in flight');

        handle.invalidate(after: const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 4, milliseconds: 999));
        expect(task.callCount, 1, reason: 'the invalidation must not join or overlap the earlier cycle');

        async.elapse(const Duration(milliseconds: 1));
        expect(task.callCount, 2, reason: 'one trailing cycle starts when the earlier cycle completes');

        async.elapse(const Duration(seconds: 5));
        expect(task.callCount, 2, reason: 'the invalidation must produce only one trailing cycle');
      });
    });

    test('manual refresh before the deadline does not consume an invalidation', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1);

        handle.invalidate(after: const Duration(seconds: 5));
        async.elapse(const Duration(seconds: 2));
        unawaited(handle.runNow());
        async.flushMicrotasks();
        expect(task.callCount, 2, reason: 'manual refresh runs independently');

        async.elapse(const Duration(seconds: 3));
        expect(task.callCount, 3, reason: 'the later automatic invalidation must still run');
      });
    });

    test('offline invalidation remains pending until reconnect', () {
      fakeAsync((async) {
        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));
        async.flushMicrotasks();

        handle.invalidate(after: const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 5));
        expect(task.callCount, 0, reason: 'automatic work must not run while offline');

        connectivity.setConnected(true);
        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'the reconnect cycle satisfies the pending invalidation');

        async.elapse(const Duration(seconds: 1));
        expect(task.callCount, 1, reason: 'the pending invalidation must not run twice');
      });
    });

    test('background invalidation remains pending until resume', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(pauseInBackground: true, jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1);

        lifecycle.current = AppLifecycleState.paused;
        handle.invalidate(after: const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 5));
        expect(task.callCount, 1, reason: 'automatic work must not run in background');

        lifecycle.current = AppLifecycleState.resumed;
        async.flushMicrotasks();
        expect(task.callCount, 2, reason: 'the resume cycle satisfies the pending invalidation');

        async.elapse(const Duration(seconds: 1));
        expect(task.callCount, 2, reason: 'the pending invalidation must not run twice');
      });
    });

    test('resume preserves a trailing invalidation behind an in-flight manual cycle', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository(workTime: const Duration(seconds: 2));
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(pauseInBackground: true, jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        expect(task.callCount, 1, reason: 'leading refresh completes');

        lifecycle.current = AppLifecycleState.paused;
        handle.invalidate(after: const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 1));

        unawaited(handle.runNow());
        async.flushMicrotasks();
        expect(task.callCount, 2, reason: 'manual cycle starts while the app is backgrounded');

        lifecycle.current = AppLifecycleState.resumed;
        async.flushMicrotasks();
        expect(task.callCount, 2, reason: 'resume must not overlap the manual cycle');

        async.elapse(const Duration(seconds: 2));
        expect(task.callCount, 3, reason: 'the pending invalidation runs after the older manual cycle');

        async.elapse(const Duration(seconds: 2));
        expect(task.callCount, 3, reason: 'only one trailing invalidation cycle is started');
      });
    });

    test('invalidated failure participates in automatic backoff', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'leading refresh succeeds');

        task.failTimes = 1;
        handle.invalidate();
        async.flushMicrotasks();
        expect(task.callCount, 2);
        expect(handle.state.phase, PollingTaskPhase.failed);

        async.elapse(const Duration(seconds: 1, milliseconds: 999));
        expect(task.callCount, 2, reason: 'automatic failure must apply exponential backoff');

        async.elapse(const Duration(milliseconds: 1));
        expect(task.callCount, 3);
      });
    });

    test('unregister cancels pending invalidation and rejects new ones', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(minutes: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1);
        expect(() => handle.invalidate(after: const Duration(seconds: -1)), throwsArgumentError);

        handle.invalidate(after: const Duration(seconds: 5));
        handle.unregister();
        async.elapse(const Duration(seconds: 10));

        expect(task.callCount, 1);
        expect(() => handle.invalidate(), throwsStateError);
      });
    });

    test('unregister stops the handle and rejects further manual runs', () {
      fakeAsync((async) {
        final task = MockRefreshableRepository();
        service = PollingService(connectivityService: connectivity, appLifecycle: lifecycle);
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        handle.unregister();

        expect(handle.isRegistered, isFalse);
        expect(handle.state.phase, PollingTaskPhase.stopped);
        expect(handle.runNow(), throwsStateError);

        final lateStates = <PollingTaskState>[];
        final lateSubscription = handle.states.listen(lateStates.add);
        async.flushMicrotasks();
        expect(lateStates.single.phase, PollingTaskPhase.stopped);
        expect(task.callCount, 0);
        unawaited(lateSubscription.cancel());
      });
    });

    test('unregister during a refresh keeps the handle stopped after completion', () {
      fakeAsync((async) {
        final task = MockRefreshableRepository(workTime: const Duration(seconds: 5));
        service = PollingService(connectivityService: connectivity, appLifecycle: lifecycle);
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        unawaited(handle.runNow());
        async.flushMicrotasks();
        expect(handle.state.phase, PollingTaskPhase.running);

        handle.unregister();
        expect(handle.state.phase, PollingTaskPhase.stopped);

        async.elapse(const Duration(seconds: 5));
        expect(task.callCount, 1);
        expect(handle.state.phase, PollingTaskPhase.stopped, reason: 'late completion must not revive the handle');
        expect(handle.isRegistered, isFalse);
      });
    });

    test('manual run unregisters an inactive task and reports the error', () {
      fakeAsync((async) {
        final task = MockRefreshableRepository()..active = false;
        service = PollingService(connectivityService: connectivity, appLifecycle: lifecycle);
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 10)));

        Object? reportedError;
        unawaited(
          handle.runNow().then<void>(
            (_) {},
            onError: (Object error, StackTrace _) {
              reportedError = error;
            },
          ),
        );
        async.flushMicrotasks();

        expect(reportedError, isA<StateError>());
        expect(task.callCount, 0);
        expect(handle.isRegistered, isFalse);
        expect(handle.state.phase, PollingTaskPhase.stopped);
      });
    });

    // Ensures exponential backoff kicks in after consecutive refresh failures,
    // increasing delay before retries and resetting after success.
    test('exponential backoff on consecutive errors', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository()..failTimes = 2;
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 1))],
          options: const PollingOptions(jitterRatio: 0),
        );

        async.flushMicrotasks();
        expect(task.callCount, 1);

        async.elapse(const Duration(seconds: 2, milliseconds: 1));
        expect(task.callCount, 2, reason: 'Second call after 2s backoff');

        async.elapse(const Duration(seconds: 4, milliseconds: 1));
        expect(task.callCount, 3, reason: 'Third call after 4s backoff');
      });
    });

    test('a cap below the base never schedules failed cycles sooner than healthy ones', () {
      fakeAsync((async) {
        connectivity.setConnected(true);
        final listener = MockRefreshableRepository()..failTimes = 2;
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0, maxBackoff: Duration(seconds: 300)),
        );
        final handle = service.register(
          PollingRegistration(listener: listener, interval: const Duration(seconds: 600)),
        );
        async.flushMicrotasks();
        expect(listener.callCount, 1);
        expect(handle.state.phase, PollingTaskPhase.failed);

        for (var calls = 2; calls <= 4; calls++) {
          async.elapse(const Duration(seconds: 599));
          expect(listener.callCount, calls - 1);
          async.elapse(const Duration(seconds: 1));
          expect(listener.callCount, calls);
          expect(handle.state.phase, calls == 2 ? PollingTaskPhase.failed : PollingTaskPhase.succeeded);
        }
      });
    });

    test('a 900-second cap gives a 300-second task backoff headroom and resets on success', () {
      fakeAsync((async) {
        connectivity.setConnected(true);
        final listener = MockRefreshableRepository()..failTimes = 3;
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0, maxBackoff: Duration(seconds: 900)),
        );
        final handle = service.register(
          PollingRegistration(listener: listener, interval: const Duration(seconds: 300)),
        );
        async.flushMicrotasks();
        expect(listener.callCount, 1);
        expect(handle.state.phase, PollingTaskPhase.failed);

        var calls = 1;
        for (final seconds in [600, 900, 900, 300]) {
          async.elapse(Duration(seconds: seconds - 1));
          expect(listener.callCount, calls);
          async.elapse(const Duration(seconds: 1));
          expect(listener.callCount, ++calls);
          expect(handle.state.phase, calls <= 3 ? PollingTaskPhase.failed : PollingTaskPhase.succeeded);
        }
      });
    });

    test('normal no-work completion succeeds and resets automatic backoff', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = _RefreshContractRepository()..failNext(StateError('first failure'), StackTrace.current);
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          options: const PollingOptions(jitterRatio: 0),
        );
        final handle = service.register(PollingRegistration(listener: task, interval: const Duration(seconds: 1)));

        async.flushMicrotasks();
        expect(task.callCount, 1);
        expect(task.remoteWorkCount, 1);
        expect(task.failures.length, 0);

        task.remoteWorkRequired = false;
        async.elapse(const Duration(seconds: 2, milliseconds: 1));
        expect(task.callCount, 2, reason: 'first automatic failure doubles the base interval');
        expect(task.remoteWorkCount, 1, reason: 'the second cycle deliberately performs no remote work');
        expect(handle.state.phase, PollingTaskPhase.succeeded);

        task
          ..remoteWorkRequired = true
          ..failNext(StateError('second failure'), StackTrace.current);
        async.elapse(const Duration(seconds: 1, milliseconds: 1));
        expect(task.callCount, 3, reason: 'normal no-work completion resets cadence to the base interval');
        expect(handle.state.phase, PollingTaskPhase.failed);

        async.elapse(const Duration(seconds: 1));
        expect(task.callCount, 3, reason: 'the new failure applies first-level backoff');

        async.elapse(const Duration(seconds: 1, milliseconds: 1));
        expect(task.callCount, 4, reason: 'backoff restarted at two seconds instead of continuing at four');
      });
    });

    // Verifies that when a listener becomes inactive (isActive = false) it is
    // automatically unregistered on the next polling tick and never called again.
    test('listener becoming inactive is unregistered on next tick', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 5))],
          options: const PollingOptions(jitterRatio: 0),
        );

        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'Leading refresh on boot');

        // Listener becomes inactive after the leading call.
        task.active = false;

        // Next tick — isActive check unregisters the listener, no refresh call.
        async.elapse(const Duration(seconds: 5, milliseconds: 600));
        expect(task.callCount, 1, reason: 'No more calls after listener became inactive');

        // Further ticks — still no calls and no crash.
        async.elapse(const Duration(seconds: 10));
        expect(task.callCount, 1);
      });
    });

    // Verifies that an inactive listener is also skipped during the leading
    // refresh triggered on reconnect or app resume.
    test('inactive listener is skipped on leading refresh (resume/reconnect)', () {
      fakeAsync((async) {
        connectivity.setConnected(true);

        final task = MockRefreshableRepository();
        service = PollingService(
          connectivityService: connectivity,
          appLifecycle: lifecycle,
          registrations: [PollingRegistration(listener: task, interval: const Duration(seconds: 60))],
          options: const PollingOptions(pauseInBackground: true, jitterRatio: 0),
        );

        async.flushMicrotasks();
        expect(task.callCount, 1);

        task.active = false;

        // Resume triggers a leading refresh — inactive listener must be skipped.
        lifecycle.current = AppLifecycleState.paused;
        lifecycle.current = AppLifecycleState.resumed;
        async.flushMicrotasks();
        expect(task.callCount, 1, reason: 'Inactive listener not refreshed on resume');
      });
    });

    // Confirms that after service.dispose() is called, all timers are canceled
    // and no further refresh calls are executed.
    test('dispose cancels timers — no further refresh calls', () async {
      connectivity.setConnected(true);

      final task = MockRefreshableRepository();
      service = PollingService(connectivityService: connectivity, appLifecycle: lifecycle);
      final handle = service.register(PollingRegistration(listener: task, interval: const Duration(milliseconds: 200)));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      await service.dispose();

      final prev = task.callCount;
      expect(handle.isRegistered, isFalse);
      expect(handle.state.phase, PollingTaskPhase.stopped);
      expect(handle.runNow(), throwsStateError);
      expect(
        () => service.register(
          PollingRegistration(listener: MockRefreshableRepository(), interval: const Duration(seconds: 1)),
        ),
        throwsStateError,
      );

      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(task.callCount, prev, reason: 'No additional refreshes should occur after dispose');
    });
  });
}

class _ControlledRefreshableRepository extends MockRefreshableRepository {
  Completer<void> _cycle = Completer<void>();

  @override
  Future<void> refresh() {
    calls++;
    return _cycle.future;
  }

  void fail(Object error) => _cycle.completeError(error);

  void prepareNextCycle() => _cycle = Completer<void>();
}

class _RefreshContractRepository extends MockRefreshableRepository {
  bool remoteWorkRequired = true;
  int remoteWorkCount = 0;
  final List<(Object, StackTrace)> failures = [];

  void failNext(Object error, StackTrace stackTrace) => failures.add((error, stackTrace));

  @override
  Future<void> refresh() {
    calls++;
    if (!remoteWorkRequired) return Future.value();

    remoteWorkCount++;
    if (failures.isNotEmpty) {
      final (error, stackTrace) = failures.removeAt(0);
      return Future.error(error, stackTrace);
    }

    return Future.value();
  }
}
