/// The phrase is free text written by someone else's registrar, so these tests
/// pin down how loosely it may be matched: loose enough to survive the call-id
/// the platform appends and a change of casing, strict enough that a status
/// reused elsewhere cannot be mistaken for a refusal to register.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  test('classifying a refused registration', () {
    const unavailable = RegistrationRejection.platformUnavailable;
    const unspecified = RegistrationRejection.unspecified;
    final cases = <(String, int?, String?, bool, RegistrationRejection)>[
      (
        'a registrar with no node to serve the account is recognised',
        503,
        'No target nodes for callid cb23792e-067b-1240-ab8d-02001700952a',
        false,
        unavailable,
      ),
      ('the phrase is matched regardless of casing', 503, 'NO TARGET NODES', false, unavailable),
      ('the same status with another phrase is not that refusal', 503, 'busy line', false, unspecified),
      ('the phrase alone, under another status, is not that refusal', 500, 'No target nodes', false, unspecified),
      ('an unrecognised refusal stays unspecified', 500, 'Timeout from BE', false, unspecified),
      ('a registrar that did not answer the REGISTER is recognised', 408, 'Request Timeout', false, unavailable),
      ('a timeout under another status is not that refusal', 503, 'Request Timeout', false, unspecified),
      ('service unavailable taken at its word: 408', 408, 'Request Timeout', true, unavailable),
      ('service unavailable taken at its word: 503', 503, 'Service Unavailable', true, unavailable),
      ('service unavailable taken at its word: no detail', null, null, true, unavailable),
      ('no detail stays unspecified', null, null, false, unspecified),
      ('no phrase stays unspecified', 503, null, false, unspecified),
      ('no status stays unspecified', null, 'No target nodes', false, unspecified),
    ];
    for (final (reason, code, phrase, serviceUnreachable, expected) in cases) {
      expect(RegistrationRejection.of(code, phrase, serviceUnreachable: serviceUnreachable), expected, reason: reason);
    }
  });

  group('what the call service reports', () {
    test('a failed registration carries its recognised reason, also when the server marks the service unavailable', () {
      const state = CallServiceState(
        registration: Registration(
          status: RegistrationStatus.registration_failed,
          code: 503,
          reason: 'No target nodes for callid abc',
        ),
      );

      expect(state.registrationRejection, RegistrationRejection.platformUnavailable);

      const marked = CallServiceState(
        registration: Registration(
          status: RegistrationStatus.registration_failed,
          code: 503,
          reason: 'Service Unavailable',
          serviceUnreachable: true,
        ),
      );

      expect(marked.registrationRejection, RegistrationRejection.platformUnavailable);
    });

    test('a healthy registration with a stale code, or none at all, reports no reason', () {
      const state = CallServiceState(
        registration: Registration(status: RegistrationStatus.registered, code: 503, reason: 'No target nodes'),
      );

      expect(state.registrationRejection, RegistrationRejection.unspecified);
      expect(const CallServiceState().registrationRejection, RegistrationRejection.unspecified);
    });
  });
}
