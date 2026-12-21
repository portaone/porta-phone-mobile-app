import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../mocks/fake_app_lifecycle.dart';

class _MockConnectivity extends Mock implements Connectivity {}

class _ControlledConnectivityChecker implements ConnectivityChecker {
  final probes = <Completer<bool>>[];
  var disposed = false;

  @override
  Future<bool> checkConnection() {
    final probe = Completer<bool>();
    probes.add(probe);
    return probe.future;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  late StreamController<List<ConnectivityResult>> changes;
  late _MockConnectivity connectivity;
  late _ControlledConnectivityChecker checker;
  late FakeAppLifecycle appLifecycle;
  late ConnectivityServiceImpl service;
  var serviceDisposed = false;

  setUp(() async {
    changes = StreamController<List<ConnectivityResult>>.broadcast(sync: true);
    connectivity = _MockConnectivity();
    checker = _ControlledConnectivityChecker();
    appLifecycle = FakeAppLifecycle();

    when(connectivity.checkConnectivity).thenAnswer((_) async => const [ConnectivityResult.wifi]);
    when(() => connectivity.onConnectivityChanged).thenAnswer((_) => changes.stream);

    service = await ConnectivityServiceImpl.create(
      connectivityChecker: checker,
      appLifecycle: appLifecycle,
      connectivity: connectivity,
    );
    serviceDisposed = false;
  });

  tearDown(() async {
    if (!serviceDisposed) await service.dispose();
    await changes.close();
  });

  group('every transport in use', () {
    test('a change of the set is emitted whole, where the single result sees only its first', () async {
      final sets = <List<ConnectivityResult>>[];
      final firsts = <ConnectivityResult>[];
      final setsSubscription = service.connectivityResultsStream.listen(sets.add);
      final firstsSubscription = service.connectivityResultStream.listen(firsts.add);
      addTearDown(setsSubscription.cancel);
      addTearDown(firstsSubscription.cancel);

      changes.add(const [ConnectivityResult.wifi, ConnectivityResult.vpn]);
      changes.add(const [ConnectivityResult.mobile]);
      await pumpEventQueue();

      expect(sets, const [
        [ConnectivityResult.wifi, ConnectivityResult.vpn],
        [ConnectivityResult.mobile],
      ]);
      expect(firsts, const [ConnectivityResult.mobile], reason: 'a VPN over the same Wi-Fi is not a new first');
      expect(service.currentConnectivityResults, const [ConnectivityResult.mobile]);
    });

    test('the same set again is not emitted', () async {
      final sets = <List<ConnectivityResult>>[];
      final subscription = service.connectivityResultsStream.listen(sets.add);
      addTearDown(subscription.cancel);

      changes.add(const [ConnectivityResult.wifi]);
      changes.add(const [ConnectivityResult.wifi]);
      await pumpEventQueue();

      expect(sets, isEmpty);
    });

    test('no transport at all reads as none, never as an empty set', () async {
      final sets = <List<ConnectivityResult>>[];
      final subscription = service.connectivityResultsStream.listen(sets.add);
      addTearDown(subscription.cancel);

      changes.add(const []);
      await pumpEventQueue();

      expect(sets, const [
        [ConnectivityResult.none],
      ]);
      expect(service.currentConnectivityResults, const [ConnectivityResult.none]);
    });
  });

  test('a stale probe cannot overwrite the latest wifi result after a flap', () async {
    final onlineStates = <bool>[];
    final subscription = service.connectionStream.listen(onlineStates.add);
    addTearDown(subscription.cancel);

    changes.add(const [ConnectivityResult.wifi]);
    changes.add(const [ConnectivityResult.none]);
    changes.add(const [ConnectivityResult.wifi]);

    expect(checker.probes, hasLength(2));

    checker.probes[1].complete(true);
    await pumpEventQueue();
    expect(onlineStates, [true]);

    checker.probes[0].complete(false);
    await pumpEventQueue();
    expect(onlineStates, [true], reason: 'the first wifi probe was superseded by the later wifi event');
  });

  test('an offline event supersedes an active online probe', () async {
    final onlineStates = <bool>[];
    final subscription = service.connectionStream.listen(onlineStates.add);
    addTearDown(subscription.cancel);

    changes.add(const [ConnectivityResult.wifi]);
    changes.add(const [ConnectivityResult.none]);
    await pumpEventQueue();

    expect(onlineStates, [false]);

    checker.probes.single.complete(true);
    await pumpEventQueue();
    expect(onlineStates, [false], reason: 'the transport is still offline when the old probe completes');
  });

  test('a probe completing after disposal does not emit', () async {
    final onlineStates = <bool>[];
    final subscription = service.connectionStream.listen(onlineStates.add);

    changes.add(const [ConnectivityResult.wifi]);
    expect(checker.probes, hasLength(1));

    await service.dispose();
    serviceDisposed = true;
    checker.probes.single.complete(true);
    await pumpEventQueue();

    expect(onlineStates, isEmpty);
    expect(checker.disposed, isTrue);
    await subscription.cancel();
  });

  group('the state read again when the app comes in front', () {
    void readGives(List<ConnectivityResult> results) {
      when(connectivity.checkConnectivity).thenAnswer((_) async => results);
    }

    Future<void> backInFront() async {
      appLifecycle.current = AppLifecycleState.paused;
      appLifecycle.current = AppLifecycleState.resumed;
      await pumpEventQueue();
    }

    test('a none that no event corrected gives way to the network read in front', () async {
      changes.add(const [ConnectivityResult.none]);
      await pumpEventQueue();
      final firsts = <ConnectivityResult>[];
      final sets = <List<ConnectivityResult>>[];
      final onlineStates = <bool>[];
      final subscriptions = [
        service.connectivityResultStream.listen(firsts.add),
        service.connectivityResultsStream.listen(sets.add),
        service.connectionStream.listen(onlineStates.add),
      ];
      for (final subscription in subscriptions) {
        addTearDown(subscription.cancel);
      }

      readGives(const [ConnectivityResult.wifi]);
      await backInFront();
      checker.probes.single.complete(true);
      await pumpEventQueue();

      expect(firsts, const [ConnectivityResult.wifi]);
      expect(sets, const [
        [ConnectivityResult.wifi],
      ]);
      expect(onlineStates, [true]);
      expect(service.currentConnectivityResult, ConnectivityResult.wifi);
    });

    test('an unchanged state read in front wakes nobody and runs no probe', () async {
      final firsts = <ConnectivityResult>[];
      final onlineStates = <bool>[];
      final subscriptions = [
        service.connectivityResultStream.listen(firsts.add),
        service.connectionStream.listen(onlineStates.add),
      ];
      for (final subscription in subscriptions) {
        addTearDown(subscription.cancel);
      }

      readGives(const [ConnectivityResult.wifi]);
      await backInFront();

      expect(firsts, isEmpty);
      expect(onlineStates, isEmpty);
      expect(checker.probes, isEmpty);
    });

    test('a change event arriving while the read is in flight wins', () async {
      final read = Completer<List<ConnectivityResult>>();
      when(connectivity.checkConnectivity).thenAnswer((_) => read.future);

      appLifecycle.current = AppLifecycleState.paused;
      appLifecycle.current = AppLifecycleState.resumed;
      changes.add(const [ConnectivityResult.mobile]);
      read.complete(const [ConnectivityResult.none]);
      await pumpEventQueue();

      expect(service.currentConnectivityResult, ConnectivityResult.mobile);
    });

    test('going away reads nothing', () async {
      clearInteractions(connectivity);

      appLifecycle.current = AppLifecycleState.paused;
      await pumpEventQueue();

      verifyNever(connectivity.checkConnectivity);
    });

    test('after disposal a return to the app reads nothing', () async {
      await service.dispose();
      serviceDisposed = true;
      clearInteractions(connectivity);

      await backInFront();

      verifyNever(connectivity.checkConnectivity);
    });
  });
}
