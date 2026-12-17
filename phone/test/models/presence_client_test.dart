import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  group('the client a presence record names', () {
    test('is read from what our clients publish', () {
      final cases = <(String, String, PresenceClient, String)>[
        (
          'the app',
          'PortaPhone/1.18.0+0 (Galaxy S24; Android: 14)',
          const PresenceClient(name: 'PortaPhone', version: '1.18.0+0', device: 'Galaxy S24', system: 'Android 14'),
          'PortaPhone 1.18.0+0 \u00b7 Galaxy S24 \u00b7 Android 14',
        ),
        (
          'the web dialer',
          'Web-dialer/0.2.13 (Chrome; macOS)',
          const PresenceClient(name: 'Web-dialer', version: '0.2.13', device: 'Chrome', system: 'macOS'),
          'Web-dialer 0.2.13 \u00b7 Chrome \u00b7 macOS',
        ),
        (
          'a brand name that has a space in it',
          'Acme Phone/2.0.0 (Pixel 9; Android: 15)',
          const PresenceClient(name: 'Acme Phone', version: '2.0.0', device: 'Pixel 9', system: 'Android 15'),
          'Acme Phone 2.0.0 \u00b7 Pixel 9 \u00b7 Android 15',
        ),
        (
          'a device name the app had to encode',
          'PortaPhone/1.0.0 (Ren%C3%A9s iPhone; iOS: 18.1)',
          const PresenceClient(name: 'PortaPhone', version: '1.0.0', device: 'Ren\u00e9s iPhone', system: 'iOS 18.1'),
          'PortaPhone 1.0.0 \u00b7 Ren\u00e9s iPhone \u00b7 iOS 18.1',
        ),
        (
          'a part the client did not give is left out',
          'Web-dialer/0.2.13 (Chrome)',
          const PresenceClient(name: 'Web-dialer', version: '0.2.13', device: 'Chrome', system: ''),
          'Web-dialer 0.2.13 \u00b7 Chrome',
        ),
      ];
      for (final (reason, userAgent, expected, label) in cases) {
        final client = PresenceClient.parse(userAgent);

        expect(client, expected, reason: reason);
        expect(client?.label, label, reason: reason);
      }
    });

    test('is not read out of what a third-party device calls itself', () {
      // A desk phone's device id, a bare word, nothing: none of these is the
      // shape our clients write, and guessing at them would invent a client.
      expect(PresenceClient.parse('Yealink T54W'), isNull);
      expect(PresenceClient.parse('Web'), isNull);
      expect(PresenceClient.parse('urn:uuid:00000000-0000-1000-8000-000a95a0e128'), isNull);
      expect(PresenceClient.parse(''), isNull);
      expect(PresenceClient.parse(null), isNull);
    });

    test('survives a percent sign that is not an encoding', () {
      // Any client may put anything into this field, and the card of the
      // contact must still open for everybody who looks at it.
      expect(PresenceClient.parse('Zoiper/5 (Ren%E9; Windows)')?.device, 'Ren%E9');
      expect(PresenceClient.parse('Acme/1.0 (100%FF; x)')?.device, '100%FF');
      expect(PresenceClient.parse('Acme/1.0 (50% off; x)')?.device, '50% off');
    });
  });
}
