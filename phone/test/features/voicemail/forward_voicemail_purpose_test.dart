import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/features/voicemail/models/models.dart';
import 'package:webtrit_phone/models/models.dart';

class _Origin extends PageRouteInfo<void> {
  const _Origin() : super('Origin');
}

// Passing a message to a colleague, as one of the reasons the app sends
// somebody to its own lists. What it will take is narrower than a transfer's:
// a forward addresses an account, not a number.
void main() {
  ForwardVoicemailPurpose purpose() => ForwardVoicemailPurpose(
    announcement: 'Choose who to forward to',
    pickLabel: (name) => 'Forward to $name',
    messageId: 'vm-1',
    origin: const _Origin(),
    onPicked: (_) {},
  );

  test('it is offered wherever a person can be recognised, and nowhere else', () {
    // Not on the keypad: a forward addresses an account on the backend and
    // nothing typed is one, so the pad would show a control that refused
    // everything. Nor anywhere with nobody in it.
    const offered = {
      MainFlavor.contacts: true,
      MainFlavor.favorites: true,
      MainFlavor.recents: true,
      MainFlavor.keypad: false,
      MainFlavor.messaging: false,
      MainFlavor.embedded: false,
      MainFlavor.voicemail: false,
    };
    offered.forEach((flavor, expected) => expect(purpose().offeredBy(flavor), expected, reason: flavor.name));
  });

  test('it does not accept a bare number, however dialable', () {
    // The difference from handing a call on: this one cannot use a number.
    expect(purpose().accepts(const DestinationCandidate(number: '1001')), isFalse);
  });
}
