import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/extensions/push_environment.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/push_notification/push_notifications.dart';
import 'package:webtrit_phone/repositories/push_delivery/push_delivery_records_repository.dart';
import 'package:webtrit_phone/repositories/push_tokens/push_tokens_repository.dart';

import '../services/services.dart';

part 'push_delivery_state.dart';

final _logger = Logger('PushDeliveryCubit');

/// Finds out whether pushes can reach this phone on the current network, and
/// keeps the answer for the session status, the Diagnostic screen and the
/// Network settings.
///
/// Pushes are the only way an incoming call reaches a closed app in push mode,
/// and a network may block them while everything else works (an operator that
/// lets only some services through). Nothing on the device reports that, so
/// this checks it in steps, cheapest first:
///
/// 1. the push service of the device is usable;
/// 2. a push token exists;
/// 3. the delivery host is reachable ([PushDeliveryChannelProbe]);
/// 4. a test push asked from the backend arrives ([PushTokensRepository.requestTestPush]).
///
/// On its own it runs 1-3 and spends a test push only to confirm a suspicion -
/// the delivery host failing [suspicionThreshold] times in a row on one
/// network. What starts an automatic check: the network changing, our server
/// becoming reachable (after a network change the check has to wait for it),
/// the push token changing, the app coming to the front. A network checked
/// less than [sameNetworkInterval] ago is left alone - unless the answer was
/// that pushes do not arrive: that one is a warning on screen, so it is looked
/// at again after [warnedNetworkInterval], with all four steps, since only a
/// test push can take back what a test push said. The user can run all four
/// steps at any time with [runManualCheck].
///
/// It only ever reports: the incoming call type is switched by the user.
/// Verdicts and dismissals are kept per network in the records repository;
/// the count of failed probes lives only as long as the cubit.
class PushDeliveryCubit extends Cubit<PushDeliveryState> {
  PushDeliveryCubit({
    required bool supported,
    required Future<PushSystemAvailability> Function() pushServiceAvailability,
    required String? Function() pushToken,
    required IncomingCallType Function() incomingCallType,
    required PushDeliveryRecordsRepository records,
    required Stream<PushTestPush> testPushes,
    bool serverReachable = false,
    Stream<bool>? serverReachability,
    Stream<String>? networkChanges,
    Stream<String?>? pushTokenChanges,
    PushDeliveryChannelProbe channelProbe = const PushDeliveryChannelProbe(),
    Future<void> Function(String nonce)? requestTestPush,
    this.testPushTimeout = const Duration(seconds: 15),
    this.recheckDelay = const Duration(minutes: 1),
    this.sameNetworkInterval = const Duration(hours: 24),
    this.warnedNetworkInterval = const Duration(hours: 1),
    this.dismissFor = const Duration(days: 7),
    this.suspicionThreshold = 2,
    DateTime Function() now = DateTime.now,
  }) : _pushServiceAvailability = pushServiceAvailability,
       _pushToken = pushToken,
       _incomingCallType = incomingCallType,
       _records = records,
       _serverReachable = serverReachable,
       _testPushes = testPushes,
       _channelProbe = channelProbe,
       _askForTestPush = requestTestPush,
       _now = now,
       super(
         PushDeliveryState(supported: supported, pushMode: incomingCallType() == IncomingCallType.pushNotification),
       ) {
    _networkSubscription = networkChanges?.listen(_onNetworkChanged);
    _serverSubscription = serverReachability?.distinct().listen(_onServerReachabilityChanged);
    // A bloc's stream carries changes only, so its first event is already one: a token that arrives after
    // the first check (a cold start uploads it a moment after the server answers) must start a new one.
    _tokenSubscription = pushTokenChanges?.distinct().listen((_) => _onPushTokenChanged());
  }

  final Future<PushSystemAvailability> Function() _pushServiceAvailability;
  final String? Function() _pushToken;
  final IncomingCallType Function() _incomingCallType;
  final PushDeliveryRecordsRepository _records;
  final Stream<PushTestPush> _testPushes;
  final PushDeliveryChannelProbe _channelProbe;

  /// Asks the backend for the test push; null where there is no backend to ask,
  /// and the step is then skipped.
  final Future<void> Function(String nonce)? _askForTestPush;
  final DateTime Function() _now;

  final Duration testPushTimeout;

  /// After a first failed probe: how soon the automatic check looks again.
  final Duration recheckDelay;

  /// A network already checked is left alone for this long.
  final Duration sameNetworkInterval;

  /// A network known not to deliver is checked again this soon: its verdict is
  /// a warning the person sees, and a network that started to deliver must not
  /// keep it for the day.
  final Duration warnedNetworkInterval;
  final Duration dismissFor;
  final int suspicionThreshold;

  StreamSubscription<String>? _networkSubscription;
  StreamSubscription<bool>? _serverSubscription;
  StreamSubscription<String?>? _tokenSubscription;
  Timer? _recheckTimer;

  /// The network the device is on; null until the first report, and no
  /// automatic check runs before it - its answer would belong to no network.
  String? _network;

  /// Our own server answering is what tells a blocked push channel from a dead
  /// network: with no server either, an automatic check proves nothing.
  bool _serverReachable;

  /// The outcome of a manual check that ended before the first network report:
  /// it belongs to the network that report names, and is filed there then.
  PushDeliveryRecord? _unfiled;

  /// Delivery host probes failed in a row, per network; reset by a passed one.
  final _channelFailures = <String, int>{};

  /// Automatic checks in a row that found no push token, per network; reset by one that found it. On a
  /// cold start the token is uploaded a moment after the server answers, so the first miss says nothing.
  final _tokenMisses = <String, int>{};
  final _random = Random();

  /// Runs every step now, whatever was checked before. For the button on the
  /// Diagnostic screen.
  Future<void> runManualCheck() => _run(manual: true);

  /// The app came to the front: time for the throttled automatic check.
  void onResumed() => unawaited(_autoCheck());

  /// The user picked another incoming call type.
  void onIncomingCallTypeChanged() {
    final pushMode = _incomingCallType() == IncomingCallType.pushNotification;
    _logger.info('Incoming call type changed, push mode: $pushMode');
    emit(state.copyWith(pushMode: pushMode));
    unawaited(_autoCheck());
  }

  /// Closes the warning for the current network for [dismissFor].
  Future<void> dismissWarning() async {
    final network = _network;
    if (network == null) return;
    _logger.info('Warning closed on "$network" for $dismissFor');
    await _records.put(network, _records.get(network).copyWith(dismissedUntil: () => _now().add(dismissFor)));
    if (!isClosed && network == _network) emit(state.copyWith(dismissed: true));
  }

  void _onNetworkChanged(String network) {
    if (network == _network) return;
    if (network == pushDeliveryNoNetwork) {
      // No network: a verdict of the last one does not hold here, and none is made.
      _logger.info('Network: $_network -> none');
      _network = network;
      _recheckTimer?.cancel();
      emit(
        state.copyWith(steps: const {}, verdict: PushDeliveryVerdict.unknown, checkedAt: () => null, dismissed: false),
      );
      return;
    }
    var record = _records.get(network);
    final unfiled = _unfiled;
    if (_network == null && unfiled != null) {
      // Checked by hand before the device said where it is: that was here.
      record = unfiled.copyWith(dismissedUntil: () => record.dismissedUntil);
      _unfiled = null;
      unawaited(_records.put(network, record));
    }
    _logger.info('Network: $_network -> $network, known as ${record.verdict.name} (checked ${record.checkedAt})');
    _network = network;
    _recheckTimer?.cancel();

    emit(
      state.copyWith(
        steps: const {},
        verdict: record.verdict,
        checkedAt: () => record.checkedAt,
        dismissed: _isDismissed(record),
      ),
    );
    unawaited(_autoCheck());
  }

  void _onServerReachabilityChanged(bool reachable) {
    _serverReachable = reachable;
    _logger.fine('Server reachable: $reachable');
    if (reachable && state.offline) emit(state.copyWith(offline: false));
    if (reachable) unawaited(_autoCheck());
  }

  /// A new token is a new registration: what was concluded with the old one
  /// (most of all "no token") may no longer hold, so the freshness of the last
  /// check does not count.
  void _onPushTokenChanged() => unawaited(_autoCheck(ignoreFreshness: true));

  bool _isDismissed(PushDeliveryRecord record) {
    final until = record.dismissedUntil;
    return until != null && _now().isBefore(until);
  }

  Future<void> _autoCheck({bool ignoreFreshness = false}) async {
    final network = _network;
    if (network == null || !state.supported || !state.pushMode || state.running) return;
    if (!_serverReachable) return;

    final record = _records.get(network);
    final checkedAt = record.checkedAt;
    final warned = record.verdict == PushDeliveryVerdict.notDelivered;
    final interval = warned ? warnedNetworkInterval : sameNetworkInterval;
    final fresh = checkedAt != null && _now().difference(checkedAt) < interval;
    // A suspicion in progress is not "fresh": it still owes its second look.
    final failures = _channelFailures[network] ?? 0;
    final misses = _tokenMisses[network] ?? 0;
    final suspicionOpen =
        (failures > 0 && failures < suspicionThreshold) || (misses > 0 && misses < suspicionThreshold);
    if (fresh && !suspicionOpen && !ignoreFreshness) return;

    await _run(manual: false, confirm: warned);
  }

  /// [confirm] makes an automatic run go on to the test push whatever the probe
  /// says, as a manual one does: for a network already known not to deliver.
  Future<void> _run({required bool manual, bool confirm = false}) async {
    if (!state.supported || state.running) return;
    if (!_serverReachable) {
      // No network, or none that reaches our server: the probe and the test push would fail for
      // that alone and blame pushes. Say so instead, and record nothing.
      _logger.info('Check asked with our server unreachable: no verdict');
      emit(state.copyWith(offline: true, steps: const {}));
      return;
    }

    // A manual run may start before the first network report; its outcome is
    // then held until the report says which network it was ([_unfiled]).
    final network = _network;
    final steps = <PushDeliveryStep, PushDeliveryStepStatus>{};
    _logger.info('${manual ? 'Manual' : 'Automatic'} check on "${network ?? '(network not reported yet)'}"');

    void step(PushDeliveryStep step, PushDeliveryStepStatus status) {
      steps[step] = status;
      if (!isClosed) emit(state.copyWith(running: true, offline: false, steps: Map.of(steps)));
    }

    Future<void> finish(PushDeliveryVerdict? verdict) async {
      var record = network == null ? (_unfiled ?? const PushDeliveryRecord()) : _records.get(network);
      if (verdict != null) {
        record = record.copyWith(
          verdict: verdict,
          checkedAt: _now,
          // A passed check ends the dismissal: the next failure is news again.
          dismissedUntil: verdict == PushDeliveryVerdict.delivered ? () => null : null,
        );
        if (network == null) {
          _unfiled = record;
        } else {
          await _records.put(network, record);
        }
      }
      _logger.info(
        'Check on "${network ?? '(network not reported yet)'}" ended: ${verdict?.name ?? 'no verdict'}, '
        'steps ${steps.map((step, status) => MapEntry(step.name, status.name))}',
      );
      if (isClosed) return;
      // The device moved on while this ran: the answer belongs to the old
      // network and stays in its record only.
      if (network != _network) {
        // Unfiled and the report came meanwhile: it is this network's answer.
        if (network == null && verdict != null) {
          final current = _network!;
          _unfiled = null;
          record = record.copyWith(dismissedUntil: () => _records.get(current).dismissedUntil);
          await _records.put(current, record);
          if (isClosed) return;
        } else {
          emit(state.copyWith(running: false));
          // The network it moved to asked for its check while this one ran and was refused: now.
          unawaited(_autoCheck());
          return;
        }
      }
      emit(
        state.copyWith(
          running: false,
          steps: Map.of(steps),
          verdict: record.verdict,
          checkedAt: () => record.checkedAt,
          dismissed: _isDismissed(record),
        ),
      );
    }

    try {
      step(PushDeliveryStep.pushService, PushDeliveryStepStatus.running);
      final availability = await _pushServiceAvailability();
      if (availability.isTerminal) {
        step(PushDeliveryStep.pushService, PushDeliveryStepStatus.failed);
        return await finish(PushDeliveryVerdict.notDelivered);
      }
      step(PushDeliveryStep.pushService, PushDeliveryStepStatus.passed);

      if (_pushToken() == null) {
        final misses = (_tokenMisses[network ?? ''] ?? 0) + 1;
        _tokenMisses[network ?? ''] = misses;
        if (!manual && misses < suspicionThreshold) {
          // Most likely still on its way: its arrival starts a check, and so does a look a minute later.
          step(PushDeliveryStep.pushToken, PushDeliveryStepStatus.pending);
          _recheckTimer?.cancel();
          _recheckTimer = Timer(recheckDelay, () => unawaited(_autoCheck()));
          return await finish(null);
        }
        step(PushDeliveryStep.pushToken, PushDeliveryStepStatus.failed);
        return await finish(PushDeliveryVerdict.notDelivered);
      }
      _tokenMisses[network ?? ''] = 0;
      step(PushDeliveryStep.pushToken, PushDeliveryStepStatus.passed);

      step(PushDeliveryStep.deliveryChannel, PushDeliveryStepStatus.running);
      final channelOk = await _channelProbe.isReachable();
      final failures = channelOk ? 0 : (_channelFailures[network ?? ''] ?? 0) + 1;
      _channelFailures[network ?? ''] = failures;
      step(PushDeliveryStep.deliveryChannel, channelOk ? PushDeliveryStepStatus.passed : PushDeliveryStepStatus.failed);

      if (!manual && !confirm) {
        if (channelOk) return await finish(PushDeliveryVerdict.delivered);
        if (failures < suspicionThreshold) {
          // One failure is not a suspicion yet: look again shortly, say nothing.
          _recheckTimer?.cancel();
          _recheckTimer = Timer(recheckDelay, () => unawaited(_autoCheck()));
          return await finish(null);
        }
      }

      if (_askForTestPush == null) {
        step(PushDeliveryStep.testPush, PushDeliveryStepStatus.skipped);
        return await finish(channelOk ? PushDeliveryVerdict.delivered : PushDeliveryVerdict.notDelivered);
      }

      step(PushDeliveryStep.testPush, PushDeliveryStepStatus.running);
      final arrived = await _requestTestPush();
      if (arrived == null) {
        // No test push was sent (Core cannot, or refused, or did not answer): the
        // verdict rests on the steps before, as when there is no way to ask.
        step(PushDeliveryStep.testPush, PushDeliveryStepStatus.skipped);
        return await finish(channelOk ? PushDeliveryVerdict.delivered : PushDeliveryVerdict.notDelivered);
      }
      step(PushDeliveryStep.testPush, arrived ? PushDeliveryStepStatus.passed : PushDeliveryStepStatus.failed);
      // The test push travels the whole way a call push does, so it outranks
      // the probe in both directions.
      await finish(arrived ? PushDeliveryVerdict.delivered : PushDeliveryVerdict.notDelivered);
    } catch (e, stackTrace) {
      _logger.warning('The check failed to run', e, stackTrace);
      await finish(null);
    }
  }

  /// Whether the test push arrived within [testPushTimeout]; null when none was
  /// sent, which says nothing about delivery.
  Future<bool?> _requestTestPush() async {
    final nonce = '${_now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
    final arrived = Completer<bool>();
    // Listen before asking: the push may outrun the answer to the request.
    final subscription = _testPushes.where((push) => push.nonce == nonce).listen((_) {
      if (!arrived.isCompleted) arrived.complete(true);
    });
    final timer = Timer(testPushTimeout, () {
      if (!arrived.isCompleted) arrived.complete(false);
    });

    try {
      await _askForTestPush!(nonce);
      return await arrived.future;
    } on PushTestUnsupported {
      _logger.info('Core cannot send a test push');
      return null;
    } on PushTestTokenMissing {
      // Core has nowhere to send a call's push either: that is pushes not arriving.
      _logger.warning('Core holds no push token of this app');
      return false;
    } catch (e) {
      // Core or the push service refused, or the request got no answer: nothing
      // was sent, so nothing is known about this network.
      _logger.warning('The test push could not be requested: $e');
      return null;
    } finally {
      timer.cancel();
      unawaited(subscription.cancel());
    }
  }

  @override
  Future<void> close() async {
    _recheckTimer?.cancel();
    await _networkSubscription?.cancel();
    await _serverSubscription?.cancel();
    await _tokenSubscription?.cancel();
    return super.close();
  }
}
