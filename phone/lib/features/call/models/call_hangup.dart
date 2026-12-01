import 'active_call.dart';

/// The server ended a call with a response code: what the call bloc hands to [CallErrorReporter]
/// so the reporter can tell the user why, the way it does for the other failures of a call.
///
/// [call] is the call as the bloc held it when the hangup came, null when it held none.
final class CallHangup {
  const CallHangup({required this.callId, required this.code, required this.reason, this.call});

  final String callId;
  final int code;
  final String reason;
  final ActiveCall? call;

  @override
  String toString() => 'CallHangup(callId: $callId, code: $code, reason: $reason)';
}
