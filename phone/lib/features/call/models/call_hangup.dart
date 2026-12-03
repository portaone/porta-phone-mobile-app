import 'active_call.dart';
import 'call_refusal_cause.dart';

/// The server ended a call with a response code: what the call bloc hands to [CallErrorReporter]
/// so the reporter can tell the user why, the way it does for the other failures of a call.
///
/// [cause] is the server's name for why it refused the call, when it gave one this build knows;
/// [serviceUnreachable] says the phone service never took the call (the SIP proxy gave no
/// response at all, or could not be reached), so [code] is the server's own SIP stack's;
/// [call] is the call as the bloc held it when the hangup came, null when it held none.
final class CallHangup {
  const CallHangup({
    required this.callId,
    required this.code,
    required this.reason,
    this.cause,
    this.serviceUnreachable = false,
    this.call,
  });

  final String callId;
  final int code;
  final String reason;
  final CallRefusalCause? cause;
  final bool serviceUnreachable;
  final ActiveCall? call;

  @override
  String toString() =>
      'CallHangup(callId: $callId, code: $code, reason: $reason, cause: $cause, '
      'serviceUnreachable: $serviceUnreachable)';
}
