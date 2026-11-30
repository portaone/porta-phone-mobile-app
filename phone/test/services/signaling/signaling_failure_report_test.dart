import 'package:flutter_test/flutter_test.dart';

import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/services/signaling/signaling.dart';

SignalingFailureInfo _closedWith(SignalingDisconnectCode code) {
  return (knownCode: code, systemCode: code.code, systemReason: 'reason');
}

void main() {
  group('a failure that is not worth a report', () {
    test('a connect attempt that never got a socket has no code to report', () {
      const SignalingFailureInfo failure = (knownCode: null, systemCode: null, systemReason: null);

      expect(isUnexpectedSignalingFailure(failure), isFalse);
    });

    test('a keepalive that timed out reconnects by itself', () {
      final failure = _closedWith(SignalingDisconnectCode.signalingKeepaliveTimeoutError);

      expect(isUnexpectedSignalingFailure(failure), isFalse);
    });

    test('a session closed for a newer one of the same client reconnects by itself', () {
      final failure = _closedWith(SignalingDisconnectCode.controllerForceAttachClose);

      expect(isUnexpectedSignalingFailure(failure), isFalse);
    });

    test('an unregistration the person asked for is not a failure', () {
      final failure = _closedWith(SignalingDisconnectCode.appUnregisteredError);

      expect(isUnexpectedSignalingFailure(failure), isFalse);
    });

    test('a controller still starting answers on the next attempt', () {
      final failure = _closedWith(SignalingDisconnectCode.controllerUnknownError);

      expect(isUnexpectedSignalingFailure(failure), isFalse);
    });
  });

  group('a failure that is reported', () {
    test('a close the server gave a code the app has no rule for', () {
      expect(isUnexpectedSignalingFailure(_closedWith(SignalingDisconnectCode.controllerExitError)), isTrue);
    });

    test('a close with a code the app does not know', () {
      const SignalingFailureInfo failure = (
        knownCode: SignalingDisconnectCode.unmappedCode,
        systemCode: 4999,
        systemReason: 'something new',
      );

      expect(isUnexpectedSignalingFailure(failure), isTrue);
    });
  });
}
