part of 'call_bloc.dart';

// The refusal of an offer the app cannot speak: how the CallBloc declines an
// offer of the far end in which no voice codec the person enabled is left.
//
// Answered, such an offer would go out with comfort noise and DTMF alone and
// the call could never carry a voice. It is refused with 488 Not Acceptable
// Here instead. `RemoteSdpSanitizer.offersVoice` judges the offer the way it
// would be set: the codecs the app does not know and the ones the person
// disabled taken out.
//
// Each refusal is called from its handler in call_bloc.dart.
//
// The first offer of an incoming call (`_refuseOfferWithoutVoice`, from
// `__onCallSignalingEventIncoming`):
//
//   1. the decline goes out with the code, through the queue of termination
//      requests, so a send lost with the signaling is replayed by the next
//      handshake;
//   2. a call already presented (it came by push and rings, or was answered)
//      is ended as a failed call that rang: its end in the state and the
//      recents (`_recordCallEnd`), and, unanswered on Android, the missed-call
//      notice.
//
// Not here: the hangup the server sends back for the decline, which only
// confirms it and is not reported (`__onCallSignalingEventHangup`), and the
// codecs taken out of an offer that keeps a voice codec (`RemoteSdpSanitizer`).
// The protocol is in docs/features/call_arch.md.

/// The SIP status an offer with no voice codec the person enabled is refused
/// with: 488 Not Acceptable Here.
const _noUsableCodec = 488;

/// How long the incoming-call handler waits for the decline to be sent before
/// it ends the call it presented. The decline is queued before it is sent, so
/// one still on its way when the wait ends is not lost: it completes on its
/// own, or the next handshake replays it from the queue.
const _offerRefusalSendWait = Duration(seconds: 1);

/// The refusals of an offer with no voice codec the person enabled.
extension _CodecRefusals on CallBloc {
  /// Declines the incoming call of [event] with [_noUsableCodec] when its
  /// offer has no voice codec the person enabled, and ends a call already
  /// presented for it. Says whether it did: the caller then stops.
  Future<bool> _refuseOfferWithoutVoice(_CallSignalingEventIncoming event, Emitter<CallState> emit) async {
    final offered = event.jsep;
    if (offered == null || sdpSanitizer?.offersVoice(offered.toDescription()) != false) return false;

    _logger.warning(
      '__onCallSignalingEventIncoming: the offer has no voice codec the person enabled - '
      'declining with $_noUsableCodec (callId: ${event.callId})',
    );
    try {
      await _dispatchTerminationRequest(
        request: QueuedTerminationRequest(
          type: QueuedTerminationRequestType.decline,
          line: event.line,
          callId: event.callId,
          code: _noUsableCodec,
        ),
        source: '__onCallSignalingEventIncoming',
      ).timeout(_offerRefusalSendWait, onTimeout: () {});
    } catch (e, s) {
      callErrorReporter.handle(e, s, '__onCallSignalingEventIncoming no usable codec decline error');
    }

    // A call that came by push already rings (or was answered) before its
    // offer arrives. It is ended here as a failed call, not left to the
    // server's hangup, which would report it as missed or leave an answered
    // call waiting for media; it leaves the trace of a call that rang.
    final presented = state.retrieveActiveCall(event.callId);
    if (presented != null) {
      if (!presented.wasHungUp) {
        final ended = _recordCallEnd(presented, emit);
        if (Platform.isAndroid && !ended.wasAccepted) {
          _onMissedCall(event.callId, ended.displayName ?? ended.handle.value);
        }
      }
      add(_ResetStateEvent.completeCall(event.callId, endReason: CallkeepEndCallReason.failed));
    }
    return true;
  }
}
