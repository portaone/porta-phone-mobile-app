import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/call_status.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/utils/utils.dart';

part 'session_status_state.dart';

part 'session_status_cubit.freezed.dart';

final _logger = Logger('SessionStatusCubit');

class SessionStatusCubit extends Cubit<SessionStatusState> {
  SessionStatusCubit({
    required PushTokensService pushTokens,
    required CallBloc callBloc,
    required AppPermissions appPermissions,
    PushDeliveryCubit? pushDeliveryCubit,
  }) : _appPermissions = appPermissions,
       super(const SessionStatusState()) {
    _pushDeliveryWarns = pushDeliveryCubit?.state.warns ?? false;
    _pushDeliverySubscription = pushDeliveryCubit?.stream.map((state) => state.warns).distinct().listen((warns) {
      _pushDeliveryWarns = warns;
      _emitCombinedStatus();
    });
    _lastPushTokensState = pushTokens.state;
    _lastCallState = callBloc.state;
    _pushTokensSubscription = pushTokens.stream.listen(_onPushTokensChanged);
    _callSubscription = callBloc.stream.listen(_onCallChanged);

    _emitCombinedStatus();
    _fetchCallDeliveryMode();
    refreshPermissionIssues();
  }

  final AppPermissions _appPermissions;

  late final StreamSubscription<PushTokensState> _pushTokensSubscription;
  late final StreamSubscription<CallState> _callSubscription;

  StreamSubscription<bool>? _pushDeliverySubscription;

  /// Whether the push delivery check concluded that pushes do not reach this
  /// phone on the current network (and the user has not closed the warning).
  bool _pushDeliveryWarns = false;

  PushTokensState? _lastPushTokensState;
  CallState? _lastCallState;
  CallkeepAndroidCallDeliveryMode _callDeliveryMode = CallkeepAndroidCallDeliveryMode.unknown;
  CallkeepSpecialPermissionStatus _fullScreenIntentStatus = CallkeepSpecialPermissionStatus.unknown;

  /// Null until the first read, so nothing is reported before the answer is known.
  bool? _microphoneGranted;

  /// Times the hold window of a transient episode (see [_emitDebounced]).
  /// Scheduled once when the episode starts and cancelled by any hard state,
  /// so oscillating reconnect attempts do not keep postponing the real status.
  final Debounce _transientDebounce = Debounce(kSignalingStatusDebounce);

  /// The latest combined state withheld during a transient episode. Updated on
  /// every transient change and emitted as-is when the window elapses; a hard
  /// state discards it. Non-null exactly while an episode is in progress.
  SessionStatusState? _pendingTransient;

  /// Whether the first combined state has been emitted. The constructor's
  /// default state was never computed from the real sources, so the first
  /// emission bypasses the smoothing instead of mistaking that default for
  /// something already on screen.
  bool _bootstrapped = false;

  void _onPushTokensChanged(PushTokensState pushTokens) {
    _lastPushTokensState = pushTokens;
    _emitCombinedStatus();
  }

  void _onCallChanged(CallState call) {
    _lastCallState = call;
    _emitCombinedStatus();
  }

  /// The call-delivery mode is a device capability that does not change at
  /// runtime, so it is fetched once at session start.
  Future<void> _fetchCallDeliveryMode() async {
    try {
      _callDeliveryMode = await WebtritCallkeepPermissions().getCallDeliveryMode();
      _emitCombinedStatus();
    } catch (e) {
      _logger.warning('fetchCallDeliveryMode', e);
    }
  }

  /// Re-reads the permissions behind the side issues: the microphone, and whether
  /// an incoming call may take over the lock screen. Unlike the call-delivery mode
  /// these are granted on a system screen, so they change behind the app's back -
  /// callers refresh them when the app comes back to the foreground.
  Future<void> refreshPermissionIssues() async {
    await Future.wait([_refreshMicrophoneStatus(), _refreshFullScreenIntentStatus()]);
    if (isClosed) return;
    _emitCombinedStatus();
  }

  Future<void> _refreshMicrophoneStatus() async {
    try {
      _microphoneGranted = await _appPermissions.isPermissionGranted(Permission.microphone);
    } catch (e) {
      _logger.warning('fetchMicrophoneStatus', e);
    }
  }

  Future<void> _refreshFullScreenIntentStatus() async {
    try {
      _fullScreenIntentStatus = await WebtritCallkeepPermissions().getFullScreenIntentPermissionStatus();
    } catch (e) {
      _logger.warning('fetchFullScreenIntentStatus', e);
    }
  }

  /// Builds the generic side-issue list from the known sources. Add a source
  /// here to surface a new issue; the UI consumes the list generically.
  List<SessionIssue> _buildIssues() {
    final issues = <SessionIssue>[];
    // Without the microphone no call can be made or answered with voice.
    if (_microphoneGranted == false) {
      issues.add(const SessionIssue(id: SessionIssueId.microphoneUnavailable, severity: SessionIssueSeverity.critical));
    }
    if (_callDeliveryMode == CallkeepAndroidCallDeliveryMode.standalone) {
      issues.add(
        const SessionIssue(id: SessionIssueId.limitedStandaloneCallMode, severity: SessionIssueSeverity.warning),
      );
    }
    // Incoming calls are lost while the app is closed, yet the app itself works:
    // a warning beside the status, not a broken session.
    if (_pushDeliveryWarns) {
      issues.add(
        const SessionIssue(id: SessionIssueId.pushDeliveryUnavailable, severity: SessionIssueSeverity.warning),
      );
    }
    // Calls still arrive without this permission, they just cannot cover the lock
    // screen - worth mentioning next to the account status, not worth alarming.
    if (_fullScreenIntentStatus.isDenied) {
      issues.add(
        const SessionIssue(id: SessionIssueId.fullScreenCallsUnavailable, severity: SessionIssueSeverity.info),
      );
    }
    return issues;
  }

  void _emitCombinedStatus() {
    final pushTokens = _lastPushTokensState;
    final call = _lastCallState;
    if (pushTokens == null || call == null) {
      _logger.warning('emitCombinedStatus: skipped — pushTokens=$pushTokens, call=$call');
      return;
    }

    final pushTokenError = pushTokens.registrationError;
    _emitDebounced(
      state.copyWith(
        status: SessionStatus(
          signalingStatus: call.status,
          pushTokenError: pushTokenError,
          registrationRejection: call.callServiceState.registrationRejection,
        ),
        issues: _buildIssues(),
      ),
    );
  }

  /// Smooths the transient reconnecting states so a reconnect cycle does not
  /// flicker the UI. Only the signaling-status dimension is held back: the
  /// push token error and the side issues are orthogonal to it and always ride
  /// through immediately. Hard states (ready, no network, unregistered) show
  /// immediately; a transient signaling status is held for
  /// [kSignalingStatusDebounce] and only surfaces if the episode outlives the
  /// window:
  ///
  /// - from ready and from unregistered the previous status stays on screen,
  ///   so the re-register blip after a recovery (or a sub-second signaling
  ///   hiccup) never reaches the UI;
  /// - from no-network a calm "connecting" shows right away: the network just
  ///   came back and deserves instant feedback, but the real derived state
  ///   still carries a stale connect error recorded during the outage;
  /// - transient-to-transient changes only update the pending state.
  ///
  /// The window is scheduled once per transient episode (not reset by further
  /// transient changes): during a prolonged outage the reconnect cycle keeps
  /// oscillating between transient states, and re-scheduling on each of them
  /// would postpone the real status forever. The very first combined state
  /// bypasses the smoothing entirely - the default constructor state was never
  /// computed from the real sources and must not be mistaken for something
  /// already on screen.
  void _emitDebounced(SessionStatusState next) {
    if (!_bootstrapped) {
      _bootstrapped = true;
      emit(next);
      return;
    }

    if (!next.status.signalingStatus.isTransientReconnecting) {
      _pendingTransient = null;
      _transientDebounce.cancel();
      emit(next);
      return;
    }

    if (_pendingTransient == null) {
      _transientDebounce.schedule(() {
        final pending = _pendingTransient;
        _pendingTransient = null;
        if (pending != null && !isClosed) emit(pending);
      });
    }
    _pendingTransient = next;

    final displayed = state.status.signalingStatus;
    final shownStatus = displayed == CallStatus.connectivityNone ? CallStatus.inProgress : displayed;
    emit(
      next.copyWith(
        status: SessionStatus(
          signalingStatus: shownStatus,
          pushTokenError: next.status.pushTokenError,
          // The refusal explains the status being shown, so it stays with it:
          // pairing a held-back status with the incoming reason would describe
          // a state that is not on screen.
          registrationRejection: state.status.registrationRejection,
        ),
      ),
    );
  }

  @override
  void onChange(Change<SessionStatusState> change) {
    super.onChange(change);
    final status = change.nextState.status;
    _logger.fine(
      'session status: ${status.signalingStatus.name}, push token error: ${status.pushTokenError}, '
      'registration rejection: ${status.registrationRejection.name}, issues: ${change.nextState.issues}',
    );
  }

  @override
  Future<void> close() {
    _transientDebounce.dispose();
    _callSubscription.cancel();
    _pushTokensSubscription.cancel();
    _pushDeliverySubscription?.cancel();
    return super.close();
  }
}
