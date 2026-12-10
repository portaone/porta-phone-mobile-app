/// The holds and unholds of the platform that wait for a call's exchange of
/// offers to end before they go to the server.
///
/// One wanted state per call, the last one asked for: a hold and an unhold
/// that both waited would otherwise go back to back once the call is quiet,
/// the second crossing the re-INVITE of the first, which the gateway drops
/// without a word. The bloc runs one wait per call and, when it ends, sends
/// what is wanted then, or nothing when the call already is in that state.
class DeferredHolds {
  final Map<String, bool> _wanted = {};

  /// Records that [callId] should end up held ([onHold]) or not. True when
  /// nothing was waiting for the call yet, so the caller starts its wait.
  bool want(String callId, {required bool onHold}) {
    final first = !_wanted.containsKey(callId);
    _wanted[callId] = onHold;
    return first;
  }

  /// Whether a hold or unhold of [callId] is waiting: a later one waits
  /// behind it rather than overtaking it.
  bool isWaiting(String callId) => _wanted.containsKey(callId);

  /// The state wanted for [callId] once its wait has ended; given out once.
  bool? take(String callId) => _wanted.remove(callId);

  void callRemoved(String callId) => _wanted.remove(callId);
}
