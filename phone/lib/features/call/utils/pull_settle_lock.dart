import 'dart:async';

/// Keeps a pulled call's controls locked while the pull settles.
///
/// After a pull PortaSIP renegotiates the call several times within a few
/// seconds (its media relay switches over, then it restores a hold), and the
/// app sends its own resume offer once those offers stop. The gateway drops a
/// hold or an unhold that crosses one of these re-INVITEs without a word, so
/// a control tapped then would show a state the server never took. The lock
/// starts when the pull is accepted and is released once the call has been
/// quiet for [quiet] with no offer of ours in flight and no resume due, or
/// after [cap] at the latest, so a resume put off for long does not keep the
/// controls dead.
class PullSettleLock {
  PullSettleLock({
    required void Function(String callId) onReleased,
    required bool Function(String callId) resumeDue,
    Timer Function(Duration, void Function())? createTimer,
    this.quiet = const Duration(milliseconds: 1500),
    this.cap = const Duration(seconds: 8),
  }) : _onReleased = onReleased,
       _resumeDue = resumeDue,
       _createTimer = createTimer ?? Timer.new;

  final void Function(String callId) _onReleased;
  final bool Function(String callId) _resumeDue;
  final Timer Function(Duration, void Function()) _createTimer;

  /// How long the call must stay without offers before the lock goes.
  final Duration quiet;

  /// The longest the lock is kept, from the accept of the pull.
  final Duration cap;

  final Map<String, _Lock> _locks = {};

  bool isLocked(String callId) => _locks.containsKey(callId);

  /// The pull of [callId] was accepted. Called for the pull's first accept
  /// only: a lock already held is kept as it is.
  void start(String callId) {
    if (_locks.containsKey(callId)) return;
    final lock = _locks[callId] = _Lock();
    lock.cap = _createTimer(cap, () => _release(callId));
    _armQuiet(callId);
  }

  /// An offer of the server arrived or was answered: the quiet time starts
  /// again.
  void activity(String callId) {
    if (!_locks.containsKey(callId)) return;
    _armQuiet(callId);
  }

  /// An offer of ours went out: the lock waits for its end ([offerDone]).
  void offerSent(String callId) {
    final lock = _locks[callId];
    if (lock == null) return;
    lock.offerInFlight = true;
    lock.quiet?.cancel();
    lock.quiet = null;
  }

  /// The offer of ours was answered, refused or lost.
  void offerDone(String callId) {
    final lock = _locks[callId];
    if (lock == null || !lock.offerInFlight) return;
    lock.offerInFlight = false;
    _armQuiet(callId);
  }

  /// The call is gone: nothing to release.
  void drop(String callId) => _locks.remove(callId)?.cancel();

  void dispose() {
    for (final lock in _locks.values) {
      lock.cancel();
    }
    _locks.clear();
  }

  void _armQuiet(String callId) {
    final lock = _locks[callId]!;
    lock.quiet?.cancel();
    lock.quiet = null;
    if (lock.offerInFlight) return;
    lock.quiet = _createTimer(quiet, () {
      lock.quiet = null;
      if (!identical(_locks[callId], lock) || lock.offerInFlight) return;
      // The resume is due at the same moment: the lock waits for it.
      if (_resumeDue(callId)) {
        _armQuiet(callId);
        return;
      }
      _release(callId);
    });
  }

  void _release(String callId) {
    final lock = _locks.remove(callId);
    if (lock == null) return;
    lock.cancel();
    _onReleased(callId);
  }
}

class _Lock {
  Timer? quiet;
  Timer? cap;
  bool offerInFlight = false;

  void cancel() {
    quiet?.cancel();
    cap?.cancel();
  }
}
