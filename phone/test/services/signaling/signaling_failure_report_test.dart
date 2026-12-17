import 'package:flutter_test/flutter_test.dart';

import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/services/signaling/signaling.dart';

SignalingFailureInfo _closedWith(SignalingDisconnectCode code) {
  return (knownCode: code, systemCode: code.code, systemReason: 'reason');
}

void main() {
  test('a failure that is not worth a report', () {
    final cases = <String, SignalingFailureInfo>{
      'a connect attempt that never got a socket has no code to report': (
        knownCode: null,
        systemCode: null,
        systemReason: null,
      ),
      'a keepalive that timed out reconnects by itself': _closedWith(
        SignalingDisconnectCode.signalingKeepaliveTimeoutError,
      ),
      'a session closed for a newer one of the same client reconnects by itself': _closedWith(
        SignalingDisconnectCode.controllerForceAttachClose,
      ),
      'an unregistration the person asked for is not a failure': _closedWith(
        SignalingDisconnectCode.appUnregisteredError,
      ),
      'a controller still starting answers on the next attempt': _closedWith(
        SignalingDisconnectCode.controllerUnknownError,
      ),
    };
    for (final MapEntry(key: reason, value: failure) in cases.entries) {
      expect(isUnexpectedSignalingFailure(failure), isFalse, reason: reason);
    }
  });

  test('a failure that is reported', () {
    final cases = <String, SignalingFailureInfo>{
      'a close the server gave a code the app has no rule for': _closedWith(
        SignalingDisconnectCode.controllerExitError,
      ),
      'a close with a code the app does not know': (
        knownCode: SignalingDisconnectCode.unmappedCode,
        systemCode: 4999,
        systemReason: 'something new',
      ),
    };
    for (final MapEntry(key: reason, value: failure) in cases.entries) {
      expect(isUnexpectedSignalingFailure(failure), isTrue, reason: reason);
    }
  });
}
