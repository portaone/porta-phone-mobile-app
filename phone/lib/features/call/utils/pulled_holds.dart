/// Calls pulled from another device of the user while that device held them.
///
/// The server leaves the hold to the device that pulled the call, and says so
/// only with its offer after the pull, which receives audio and sends none.
/// The call is then held from this device, once: the hold belongs to the user
/// after that, and a later offer of that kind must not hold a call the user
/// has resumed.
class PulledHolds {
  final Set<String> _held = {};

  /// Whether [callId] is to be held for the offer that came with its pull.
  /// True once for a call.
  bool holdOnce(String callId) => _held.add(callId);

  void callRemoved(String callId) => _held.remove(callId);
}
