/// Holds the app asked of the platform for a call's pull, not the user.
///
/// The server keeps a call on hold when it is pulled from a device that held
/// it and leaves the resume to this one; the app then holds the call itself,
/// through the platform, as the Hold button does. The hold the platform
/// performs for it is told from the user's by this mark: the gateway drops a
/// hold that reaches it during a re-INVITE without a word, and nobody is
/// there to tap Hold again, so this one is confirmed and sent again.
class PulledHolds {
  final Set<String> _asked = {};

  /// The platform is being asked to hold [callId] for its pull.
  void asked(String callId) => _asked.add(callId);

  /// Whether the hold of [callId] being performed is the one asked for its
  /// pull. Given out once.
  bool take(String callId) => _asked.remove(callId);

  void callRemoved(String callId) => _asked.remove(callId);
}
