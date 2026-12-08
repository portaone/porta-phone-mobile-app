/// Calls that were held from this device for their pull.
///
/// The server keeps a call on hold when it is pulled from a device that held
/// it and leaves the resume to this one; the app then holds the call itself.
/// When the user resumes such a call an offer of this side follows the
/// unhold, so the resume of such a call has to be told from any other.
class PulledHolds {
  final Set<String> _held = {};

  /// [callId] is being held for its pull.
  void heldForPull(String callId) => _held.add(callId);

  /// Whether the resume of [callId] being performed ends the hold of its
  /// pull. Given out once: a hold after that is an ordinary one.
  bool takeHeld(String callId) => _held.remove(callId);

  void callRemoved(String callId) => _held.remove(callId);
}
