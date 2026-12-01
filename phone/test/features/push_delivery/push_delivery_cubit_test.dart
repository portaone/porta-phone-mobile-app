import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/extensions/push_environment.dart';
import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/push_notification/push_notifications.dart';
import 'package:webtrit_phone/repositories/push_delivery/push_delivery_records_repository.dart';
import 'package:webtrit_phone/repositories/push_tokens/push_tokens_repository.dart';

class _Probe extends PushDeliveryChannelProbe {
  _Probe(this.reachable, {this.held});

  bool reachable;
  int calls = 0;

  /// While set, a probe waits for it instead of answering at once.
  Completer<bool>? held;

  @override
  Future<bool> isReachable() async {
    calls++;
    return held?.future ?? reachable;
  }
}

/// A Core without the test push endpoint.
class _OldCore {
  int requests = 0;

  Future<void> request(String nonce) async {
    requests++;
    throw const PushTestUnsupported();
  }
}

/// Answers a request with the push itself when [delivers], as a backend whose
/// push gets through would.
class _Requester {
  _Requester(this._pushes, {required this.delivers});

  final StreamController<PushTestPush> _pushes;
  bool delivers;
  int requests = 0;

  Future<void> request(String nonce) async {
    requests++;
    if (delivers) _pushes.add(PushTestPush('id', nonce));
  }
}

class _Records implements PushDeliveryRecordsRepository {
  final map = <String, PushDeliveryRecord>{};

  @override
  PushDeliveryRecord get(String network) => map[network] ?? const PushDeliveryRecord();

  @override
  Future<void> put(String network, PushDeliveryRecord record) async => map[network] = record;
}

void main() {
  late StreamController<PushTestPush> pushes;
  late StreamController<String> networks;
  late StreamController<bool> server;
  late StreamController<String?> tokens;
  late _Records records;
  late _Probe probe;
  late PushSystemAvailability availability;
  late String? token;
  late IncomingCallType callType;
  late bool serverReachable;

  setUp(() {
    pushes = StreamController<PushTestPush>.broadcast();
    networks = StreamController<String>.broadcast();
    server = StreamController<bool>.broadcast();
    tokens = StreamController<String?>.broadcast();
    records = _Records();
    probe = _Probe(true);
    availability = PushSystemAvailability.success;
    token = 'token';
    callType = IncomingCallType.pushNotification;
    serverReachable = true;
  });

  tearDown(() async {
    await pushes.close();
    await networks.close();
    await server.close();
    await tokens.close();
  });

  PushDeliveryCubit build({
    Future<void> Function(String nonce)? requestTestPush,
    DateTime Function() now = DateTime.now,
  }) {
    return PushDeliveryCubit(
      supported: true,
      pushServiceAvailability: () async => availability,
      pushToken: () => token,
      incomingCallType: () => callType,
      records: records,
      testPushes: pushes.stream,
      serverReachable: serverReachable,
      serverReachability: server.stream,
      networkChanges: networks.stream,
      pushTokenChanges: tokens.stream,
      channelProbe: probe,
      requestTestPush: requestTestPush,
      now: now,
    );
  }

  group('manual check', () {
    test('all local steps pass, no test push on the backend: delivered, test push skipped', () async {
      final cubit = build();
      await cubit.runManualCheck();

      expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
      expect(cubit.state.statusOf(PushDeliveryStep.pushService), PushDeliveryStepStatus.passed);
      expect(cubit.state.statusOf(PushDeliveryStep.pushToken), PushDeliveryStepStatus.passed);
      expect(cubit.state.statusOf(PushDeliveryStep.deliveryChannel), PushDeliveryStepStatus.passed);
      expect(cubit.state.statusOf(PushDeliveryStep.testPush), PushDeliveryStepStatus.skipped);
      expect(cubit.state.warns, isFalse);
      await cubit.close();
    });

    test('push service missing: stops there and warns', () async {
      availability = PushSystemAvailability.missing;
      final cubit = build();
      await cubit.runManualCheck();

      expect(cubit.state.statusOf(PushDeliveryStep.pushService), PushDeliveryStepStatus.failed);
      expect(cubit.state.statusOf(PushDeliveryStep.pushToken), PushDeliveryStepStatus.pending);
      expect(probe.calls, 0);
      expect(cubit.state.warns, isTrue);
      await cubit.close();
    });

    test('no token: warns without probing', () async {
      token = null;
      final cubit = build();
      await cubit.runManualCheck();

      expect(cubit.state.statusOf(PushDeliveryStep.pushToken), PushDeliveryStepStatus.failed);
      expect(probe.calls, 0);
      expect(cubit.state.warns, isTrue);
      await cubit.close();
    });

    test('a Core without the endpoint makes the step not available, not failed', () async {
      probe.reachable = false;
      final requester = _OldCore();
      final cubit = build(requestTestPush: requester.request);
      await cubit.runManualCheck();

      expect(requester.requests, 1);
      expect(cubit.state.statusOf(PushDeliveryStep.testPush), PushDeliveryStepStatus.skipped);
      expect(cubit.state.verdict, PushDeliveryVerdict.notDelivered, reason: 'the probe decides then');
      await cubit.close();
    });

    test('a test push Core could not send says nothing: the verdict rests on the probe', () async {
      final cubit = build(requestTestPush: (_) async => throw Exception('502 push_send_issue'));
      await cubit.runManualCheck();

      expect(cubit.state.statusOf(PushDeliveryStep.testPush), PushDeliveryStepStatus.skipped);
      expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
      expect(cubit.state.warns, isFalse);
      await cubit.close();
    });

    test('a Core that holds no push token of the app is pushes not arriving', () async {
      final cubit = build(requestTestPush: (_) async => throw const PushTestTokenMissing());
      await cubit.runManualCheck();

      expect(cubit.state.statusOf(PushDeliveryStep.testPush), PushDeliveryStepStatus.failed);
      expect(cubit.state.warns, isTrue);
      await cubit.close();
    });

    test('with a reachable push server an older Core leaves the verdict delivered', () async {
      final cubit = build(requestTestPush: _OldCore().request);
      await cubit.runManualCheck();

      expect(cubit.state.statusOf(PushDeliveryStep.testPush), PushDeliveryStepStatus.skipped);
      expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
      await cubit.close();
    });

    test('with our server unreachable it says so, probes nothing and records nothing', () async {
      serverReachable = false;
      probe.reachable = false;
      final cubit = build(requestTestPush: _Requester(pushes, delivers: false).request);
      networks.add('none');
      await pumpEventQueue();

      await cubit.runManualCheck();

      expect(cubit.state.offline, isTrue);
      expect(cubit.state.warns, isFalse);
      expect(cubit.state.verdict, PushDeliveryVerdict.unknown);
      expect(probe.calls, 0);
      expect(records.map, isEmpty);

      server.add(true);
      await pumpEventQueue();
      expect(cubit.state.offline, isFalse, reason: 'the server answers again');
      await cubit.close();
    });

    test('no network shows no verdict, not even one recorded under its name before', () async {
      records.map['none'] = const PushDeliveryRecord(verdict: PushDeliveryVerdict.notDelivered);
      records.map['wifi'] = PushDeliveryRecord(verdict: PushDeliveryVerdict.notDelivered, checkedAt: DateTime.now());
      final cubit = build();
      networks.add('wifi');
      await pumpEventQueue();
      expect(cubit.state.warns, isTrue);

      networks.add('none');
      await pumpEventQueue();
      expect(cubit.state.verdict, PushDeliveryVerdict.unknown);
      expect(cubit.state.warns, isFalse);
      await cubit.close();
    });

    test('the test push arriving outranks a failed probe', () async {
      probe.reachable = false;
      final cubit = build(requestTestPush: _Requester(pushes, delivers: true).request);
      await cubit.runManualCheck();

      expect(cubit.state.statusOf(PushDeliveryStep.deliveryChannel), PushDeliveryStepStatus.failed);
      expect(cubit.state.statusOf(PushDeliveryStep.testPush), PushDeliveryStepStatus.passed);
      expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
      await cubit.close();
    });

    test('the test push not arriving outranks a passed probe', () {
      fakeAsync((async) {
        final cubit = build(requestTestPush: _Requester(pushes, delivers: false).request);
        cubit.runManualCheck();
        async.elapse(const Duration(seconds: 14));
        expect(cubit.state.running, isTrue);
        async.elapse(const Duration(seconds: 2));

        expect(cubit.state.running, isFalse);
        expect(cubit.state.statusOf(PushDeliveryStep.testPush), PushDeliveryStepStatus.failed);
        expect(cubit.state.verdict, PushDeliveryVerdict.notDelivered);
        cubit.close();
      });
    });

    test('a test push of another request does not count', () {
      fakeAsync((async) {
        final cubit = build(requestTestPush: _Requester(pushes, delivers: false).request);
        cubit.runManualCheck();
        async.flushMicrotasks();
        pushes.add(PushTestPush('id', 'someone-else'));
        async.elapse(const Duration(seconds: 16));

        expect(cubit.state.verdict, PushDeliveryVerdict.notDelivered);
        cubit.close();
      });
    });
  });

  group('automatic check', () {
    test('one failed probe says nothing; the second in a row asks for a test push', () {
      fakeAsync((async) {
        probe.reachable = false;
        final requester = _Requester(pushes, delivers: false);
        final cubit = build(requestTestPush: requester.request);

        networks.add('mobile');
        async.flushMicrotasks();
        expect(probe.calls, 1);
        expect(requester.requests, 0);
        expect(cubit.state.verdict, PushDeliveryVerdict.unknown);
        expect(cubit.state.warns, isFalse);

        async.elapse(const Duration(minutes: 1));
        expect(probe.calls, 2);
        expect(requester.requests, 1);
        async.elapse(const Duration(seconds: 16));

        expect(cubit.state.verdict, PushDeliveryVerdict.notDelivered);
        expect(cubit.state.warns, isTrue);
        cubit.close();
      });
    });

    test('a suspicion the test push refutes does not warn', () {
      fakeAsync((async) {
        probe.reachable = false;
        final cubit = build(requestTestPush: _Requester(pushes, delivers: true).request);

        networks.add('mobile');
        async.elapse(const Duration(minutes: 2));

        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        expect(cubit.state.warns, isFalse);
        cubit.close();
      });
    });

    test('a passed probe spends no test push and is not repeated on the same network', () {
      fakeAsync((async) {
        final requester = _Requester(pushes, delivers: true);
        final start = DateTime(2026, 12, 1);
        final cubit = build(requestTestPush: requester.request, now: () => start.add(async.elapsed));

        networks.add('wifi');
        async.flushMicrotasks();
        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        expect(requester.requests, 0);

        cubit.onResumed();
        async.elapse(const Duration(hours: 1));
        expect(probe.calls, 1);

        async.elapse(const Duration(hours: 24));
        cubit.onResumed();
        async.flushMicrotasks();
        expect(probe.calls, 2);
        cubit.close();
      });
    });

    test('waits for our server after a network change, then runs', () {
      fakeAsync((async) {
        serverReachable = false;
        final cubit = build();
        networks.add('mobile');
        async.flushMicrotasks();
        expect(probe.calls, 0);

        server.add(true);
        async.flushMicrotasks();
        expect(probe.calls, 1);
        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        cubit.close();
      });
    });

    test('does not run under the persistent connection, and runs once push is chosen again', () {
      fakeAsync((async) {
        callType = IncomingCallType.socket;
        final cubit = build();
        networks.add('mobile');
        cubit.onResumed();
        async.flushMicrotasks();
        expect(probe.calls, 0);

        callType = IncomingCallType.pushNotification;
        cubit.onIncomingCallTypeChanged();
        async.flushMicrotasks();
        expect(probe.calls, 1);
        cubit.close();
      });
    });

    test('does not run before the first network report', () {
      fakeAsync((async) {
        final cubit = build();
        cubit.onResumed();
        server.add(true);
        async.flushMicrotasks();
        expect(probe.calls, 0);
        cubit.close();
      });
    });

    test('a cold start: the token comes after the first check - no warning, the check is done again', () {
      // The order a pool phone showed (device-1, s3, 2026-12-02): the server reachable at 00.061, the
      // network reported at 00.416, the push token uploaded at 00.642.
      fakeAsync((async) {
        token = null;
        serverReachable = false;
        final cubit = build();
        server.add(true);
        async.flushMicrotasks();
        networks.add('wifi');
        async.flushMicrotasks();
        expect(cubit.state.warns, isFalse, reason: 'a token still on its way is not a missing one');

        async.elapse(const Duration(milliseconds: 230));
        token = 'token';
        tokens.add('token');
        async.flushMicrotasks();

        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        expect(cubit.state.warns, isFalse);
        cubit.close();
      });
    });

    test('a token that never comes warns at the second look, a minute later', () {
      fakeAsync((async) {
        token = null;
        final cubit = build();
        networks.add('wifi');
        async.flushMicrotasks();
        expect(cubit.state.warns, isFalse);

        async.elapse(const Duration(minutes: 1));
        expect(cubit.state.statusOf(PushDeliveryStep.pushToken), PushDeliveryStepStatus.failed);
        expect(cubit.state.warns, isTrue);
        cubit.close();
      });
    });

    test('a new push token re-checks a network checked a moment ago', () {
      fakeAsync((async) {
        token = null;
        final cubit = build();
        networks.add('wifi');
        async.flushMicrotasks();
        cubit.runManualCheck();
        async.flushMicrotasks();
        expect(cubit.state.warns, isTrue, reason: 'by hand a missing token fails at once');

        token = 'token';
        tokens.add('token');
        async.flushMicrotasks();

        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        expect(cubit.state.warns, isFalse);
        cubit.close();
      });
    });

    test('a network checked in an earlier launch is not checked again within the interval', () {
      fakeAsync((async) {
        final start = DateTime(2026, 12, 1);
        records.map['wifi'] = PushDeliveryRecord(
          verdict: PushDeliveryVerdict.delivered,
          checkedAt: start.subtract(const Duration(hours: 2)),
        );
        final cubit = build(now: () => start.add(async.elapsed));

        networks.add('wifi');
        async.flushMicrotasks();

        expect(probe.calls, 0);
        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        cubit.close();
      });
    });

    test('a network known not to deliver warns at once from its record and is left alone for an hour', () {
      fakeAsync((async) {
        final start = DateTime(2026, 12, 1);
        records.map['wifi'] = PushDeliveryRecord(
          verdict: PushDeliveryVerdict.notDelivered,
          checkedAt: start.subtract(const Duration(minutes: 30)),
        );
        final requester = _Requester(pushes, delivers: true);
        final cubit = build(requestTestPush: requester.request, now: () => start.add(async.elapsed));

        networks.add('wifi');
        async.flushMicrotasks();

        expect(probe.calls, 0);
        expect(requester.requests, 0);
        expect(cubit.state.warns, isTrue);
        cubit.close();
      });
    });

    test('a network known not to deliver is checked again after an hour, test push included', () {
      fakeAsync((async) {
        final start = DateTime(2026, 12, 1);
        records.map['wifi'] = PushDeliveryRecord(
          verdict: PushDeliveryVerdict.notDelivered,
          checkedAt: start.subtract(const Duration(hours: 2)),
        );
        // The probe passes, as it did when only the test push failed: only a test push can take that back.
        final requester = _Requester(pushes, delivers: true);
        final cubit = build(requestTestPush: requester.request, now: () => start.add(async.elapsed));

        networks.add('wifi');
        async.flushMicrotasks();

        expect(requester.requests, 1);
        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        expect(cubit.state.warns, isFalse);
        expect(records.map['wifi']!.verdict, PushDeliveryVerdict.delivered);
        cubit.close();
      });
    });

    test('a network that still does not deliver after an hour keeps its warning', () {
      fakeAsync((async) {
        final start = DateTime(2026, 12, 1);
        records.map['wifi'] = PushDeliveryRecord(
          verdict: PushDeliveryVerdict.notDelivered,
          checkedAt: start.subtract(const Duration(hours: 2)),
        );
        final requester = _Requester(pushes, delivers: false);
        final cubit = build(requestTestPush: requester.request, now: () => start.add(async.elapsed));

        networks.add('wifi');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 16));

        expect(requester.requests, 1);
        expect(cubit.state.warns, isTrue);
        expect(records.map['wifi']!.checkedAt, isNot(start.subtract(const Duration(hours: 2))));
        cubit.close();
      });
    });

    test('a network change while a check runs: the answer is filed under the old one, the new one is checked next', () {
      fakeAsync((async) {
        final held = Completer<bool>();
        probe = _Probe(true, held: held);
        final cubit = build();

        networks.add('wifi');
        async.flushMicrotasks();
        expect(probe.calls, 1);

        networks.add('mobile');
        async.flushMicrotasks();
        expect(probe.calls, 1, reason: 'one check at a time');

        held.complete(true);
        probe.held = null;
        async.flushMicrotasks();

        expect(records.map['wifi']!.verdict, PushDeliveryVerdict.delivered);
        expect(probe.calls, 2);
        expect(records.map['mobile']!.verdict, PushDeliveryVerdict.delivered);
        expect(cubit.state.verdict, PushDeliveryVerdict.delivered);
        cubit.close();
      });
    });

    test('a check by hand before the first network report is filed under the network it names', () async {
      probe.reachable = false;
      final cubit = build();
      await cubit.runManualCheck();
      expect(cubit.state.warns, isTrue);

      networks.add('wifi');
      await pumpEventQueue();

      expect(cubit.state.verdict, PushDeliveryVerdict.notDelivered);
      expect(cubit.state.warns, isTrue, reason: 'the report must not wipe the answer just given');
      expect(records.map['wifi']!.verdict, PushDeliveryVerdict.notDelivered);
      expect(records.map.containsKey(''), isFalse);
      await cubit.close();
    });

    test('each network keeps its own verdict', () {
      fakeAsync((async) {
        probe.reachable = false;
        final cubit = build();

        networks.add('mobile');
        async.elapse(const Duration(minutes: 2));
        expect(cubit.state.warns, isTrue);

        probe.reachable = true;
        networks.add('wifi');
        async.flushMicrotasks();
        expect(cubit.state.warns, isFalse);

        networks.add('mobile');
        async.flushMicrotasks();
        expect(cubit.state.verdict, PushDeliveryVerdict.notDelivered);
        expect(cubit.state.warns, isTrue);
        cubit.close();
      });
    });
  });

  group('warning', () {
    test('switching to the persistent connection silences it', () async {
      token = null;
      final cubit = build();
      await cubit.runManualCheck();
      expect(cubit.state.warns, isTrue);

      callType = IncomingCallType.socket;
      cubit.onIncomingCallTypeChanged();
      expect(cubit.state.warns, isFalse);
      await cubit.close();
    });

    test('a dismissal holds for a week on that network, and a passed check clears it', () {
      fakeAsync((async) {
        var now = DateTime(2026, 12, 1);
        token = null;
        final cubit = PushDeliveryCubit(
          supported: true,
          pushServiceAvailability: () async => availability,
          pushToken: () => token,
          incomingCallType: () => callType,
          records: records,
          testPushes: pushes.stream,
          serverReachable: true,
          networkChanges: networks.stream,
          channelProbe: probe,
          now: () => now,
        );
        networks.add('mobile');
        async.elapse(const Duration(minutes: 1));
        expect(cubit.state.warns, isTrue);

        cubit.dismissWarning();
        async.flushMicrotasks();
        expect(cubit.state.warns, isFalse);
        expect(records.map['mobile']!.dismissedUntil, now.add(const Duration(days: 7)));

        now = now.add(const Duration(days: 6));
        cubit.runManualCheck();
        async.flushMicrotasks();
        expect(cubit.state.verdict, PushDeliveryVerdict.notDelivered);
        expect(cubit.state.warns, isFalse);

        now = now.add(const Duration(days: 2));
        cubit.runManualCheck();
        async.flushMicrotasks();
        expect(cubit.state.warns, isTrue);
        cubit.close();
      });
    });
  });
}
