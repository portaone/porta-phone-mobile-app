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
// Two offers are refused here, each from its handler in call_bloc.dart.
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
// The offer of an update of the far end, a re-INVITE (`_refuseUpdateWithoutVoice`,
// from `_answerCallUpdate`), before anything of it is taken:
//
//   1. only where the core names the request (`decline_update` of the system
//      info); elsewhere the update is answered as before;
//   2. `decline_update` goes out with the code, and the reply is waited for:
//      Core acknowledges the request, the media server's word follows for the
//      same transaction (`update_declined`, or an error), and a Core that
//      passes no word on is waited for `declineUpdateReplyWait`;
//   3. the attempt ends as `CallUpdateAnswer.declined` - the call keeps its
//      media - or, refused by the server, the update is answered as before;
//      lost with the signaling, it stays owed as a lost answer does.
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

  /// Refuses the far end's update of [call], whose offer has no voice codec
  /// the person enabled, with [_noUsableCodec] and says how the attempt ends:
  /// [CallUpdateAnswer.declined] when the server took
  /// the refusal, what [_answerLost] says when the signaling went down with
  /// it (the update stays owed, and the next handshake hands it over again),
  /// and null when the update is to be answered as before: the core does not
  /// name the request (`decline_update` of the system info; a core without
  /// it closes the signaling on a request it does not know and the call would
  /// be lost), or the server refused it.
  ///
  /// Core acknowledges the request when it passes it on; the media server's
  /// word comes after, for the same transaction: `update_declined`, or an
  /// error ([CallSignaling.exchange]). A Core that passes no word of a taken
  /// refusal on is waited for [declineUpdateReplyWait]: no error by then is
  /// the refusal taken.
  Future<CallUpdateAnswer?> _refuseUpdateWithoutVoice(ActiveCall call) async {
    if (!capabilities.isUpdateDeclineEnabled) {
      _logger.warning(
        '__onMutationSignalingCallUpdating: the offer has no voice codec the person enabled, '
        'and the core cannot refuse an update - answering it (callId: ${call.callId})',
      );
      return null;
    }
    _logger.warning(
      '__onMutationSignalingCallUpdating: the offer has no voice codec the person enabled - '
      'declining the update with $_noUsableCodec (callId: ${call.callId})',
    );
    final transaction = WebtritSignalingClient.generateTransactionId();
    final sentOn = _renegotiationCoordinator.connection;
    final (:outcome, :reply) = await _callSignaling.exchange(
      DeclineUpdateRequest(transaction: transaction, line: call.line, callId: call.callId, code: _noUsableCodec),
      transaction: transaction,
      replyWait: declineUpdateReplyWait,
    );
    switch (outcome) {
      case SignalingNotSent():
      case SignalingLost():
        _logger.warning('__onMutationSignalingCallUpdating: the refusal was lost with the signaling');
        return _answerLost();
      case SignalingRefused(:final error):
        _logger.warning(
          '__onMutationSignalingCallUpdating: the server refused the refusal ($error) - answering the update',
        );
        return null;
      case SignalingSent():
    }
    if (reply is CallErrorEvent) {
      _logger.warning(
        '__onMutationSignalingCallUpdating: the media server refused the refusal '
        '(code=${reply.code} reason="${reply.reason}") - answering the update',
      );
      return null;
    }
    // No word may also mean the session that carried the refusal is gone:
    // then it was not taken, and the update stays owed.
    final sessionLost = !_callSignaling.isConnected || _renegotiationCoordinator.connection != sentOn;
    if (reply == null && sessionLost) {
      _logger.warning('__onMutationSignalingCallUpdating: the signaling went down before the refusal was taken');
      return _answerLost();
    }
    return CallUpdateAnswer.declined;
  }
}
