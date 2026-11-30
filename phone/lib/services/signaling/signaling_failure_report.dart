import 'package:logging/logging.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/utils/utils.dart';

import 'signaling_reconnect_controller.dart';

final _logger = Logger('SignalingFailureReport');

/// Logs and reports a signaling connection failure the reconnect policy gave
/// up waiting on; expected, self-healing ones are only logged.
void reportSignalingFailure(SignalingFailureInfo failure) {
  final (:knownCode, :systemCode, :systemReason) = failure;

  if (!isUnexpectedSignalingFailure(failure)) {
    // The controller that is still starting is the one worth a second look in
    // a log; the rest are routine.
    final level = knownCode == SignalingDisconnectCode.controllerUnknownError ? Level.WARNING : Level.FINE;
    _logger.log(level, 'onConnectionFailed: silent reconnect for code=$knownCode');
    return;
  }

  // Record unexpected disconnects with as much detail as possible to facilitate debugging and resolution.
  //
  // If you encounter a new disconnect code in the wild, add it to [isUnexpectedSignalingFailure]
  // and monitor its frequency and impact before deciding whether to log it as a warning or fine level.
  _logger.severe('onConnectionFailed: $failure');
  CrashlyticsUtils.recordError(
    'Signaling - onConnectionFailed ${knownCode?.name}',
    information: ['knownCode: $knownCode', 'systemCode: $systemCode', 'systemReason: $systemReason'],
  );
}

/// Whether [failure] says something about the app or the server, as opposed to
/// one that is expected and heals with the next reconnect.
bool isUnexpectedSignalingFailure(SignalingFailureInfo failure) {
  switch (failure.knownCode) {
    case null:
      // A connect attempt that never got a socket: there is no close code or
      // reason, only the fact that the server was not reached. It follows
      // every loss of the network and every restart of the server, and a
      // report of it would carry nothing but nulls.
      return false;
    case SignalingDisconnectCode.signalingKeepaliveTimeoutError:
    case SignalingDisconnectCode.controllerForceAttachClose:
    case SignalingDisconnectCode.appUnregisteredError:
      // Expected silent reconnect: keepalive timeout on lock-screen, duplicate-session
      // cleanup, or SIP unregistration after the user toggles Online off.
      return false;
    case SignalingDisconnectCode.controllerUnknownError:
      // controllerUnknownError (4400): the server-side Controller process died because
      // the Janus connection went down. The new WebSocket timed out (GenServer.call,
      // 5s default) waiting for the Controller to finish re-initializing (new Janus
      // session + SIP registration). The Controller continues initializing in the
      // background - the next reconnect attempt will succeed once it is ready.
      return false;
    default:
      return true;
  }
}
