import 'package:test/test.dart';

import 'package:signaling/src/events/events.dart';

void main() {
  group('$RegistrationFailedEvent', () {
    test('a failure the server marks as the service unavailable carries the mark', () {
      final event = RegistrationFailedEvent.fromJson({
        'event': 'registration_failed',
        'code': 408,
        'reason': 'Request Timeout',
        'service_unreachable': true,
      });

      expect(event, const RegistrationFailedEvent(code: 408, reason: 'Request Timeout', serviceUnreachable: true));
      expect(event.toJson()['service_unreachable'], isTrue);
    });

    test('a failure with no mark is a refusal of the registrar', () {
      final event = RegistrationFailedEvent.fromJson({
        'event': 'registration_failed',
        'code': 403,
        'reason': 'Forbidden',
      });

      expect(event.serviceUnreachable, isFalse);
      expect(event.toJson().containsKey('service_unreachable'), isFalse);
    });
  });
}
