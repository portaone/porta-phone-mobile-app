/// Calls pulled from another device of the user while that device held them.
///
/// The server leaves the hold to the device that pulled the call: its offer
/// after the pull only receives audio. Such a call is shown held, so the user
/// can resume it, but the hold itself has nothing to send: the far end is on
/// hold already. The mark is set when that offer is answered and taken by the
/// hold the platform then performs, which only records the state. The resume
/// that follows is an ordinary unhold.
class PulledHolds {
  final Set<String> _marked = {};

  /// The answered offer after the pull of [callId] left the call held.
  void heldAfterPull(String callId) => _marked.add(callId);

  /// Whether the hold of [callId] being performed only records the hold the
  /// pull came with, so nothing is to be sent. Given out once.
  bool takeMark(String callId) => _marked.remove(callId);

  /// The platform refused the hold that was to record the state: the call
  /// stays shown live, and a hold the user asks for later is sent as usual.
  void holdRefused(String callId) => _marked.remove(callId);

  void callRemoved(String callId) => _marked.remove(callId);
}
