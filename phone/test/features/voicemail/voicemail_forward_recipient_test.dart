import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/voicemail/extensions/extensions.dart';
import 'package:webtrit_phone/models/models.dart';

// Who a voicemail may be forwarded to. Forwarding addresses a user on the
// backend, not a phone number, so a row that merely looks like a colleague is
// not one - and the cost of getting this wrong is a message sent to the wrong
// place, or to oneself.
void main() {
  Contact contact({
    ContactSourceType sourceType = ContactSourceType.external,
    String? sourceId = 'user-7',
    bool? isCurrentUser = false,
  }) => Contact(
    id: 1,
    sourceType: sourceType,
    kind: ContactKind.visible,
    sourceId: sourceId,
    isCurrentUser: isCurrentUser,
  );

  test('only a colleague from the backend with an id of their own, who is not the user, can receive a forward', () {
    final cases = <String, (Contact, bool)>{
      'a colleague from the backend': (contact(), true),
      // A device contact has no account on the backend, so there is nothing to
      // address even when the person behind it is a colleague.
      'a contact from the phone': (contact(sourceType: ContactSourceType.local), false),
      // The prefixed forms are what this app invents when the server sent no id.
      // Sending one of them as a user id addresses nobody.
      'a number id the app gave': (contact(sourceId: 'number_1001'), false),
      'an email id the app gave': (contact(sourceId: 'email_ada@example.test'), false),
      'a hash id the app gave': (contact(sourceId: 'hash_-12345'), false),
      'no id': (contact(sourceId: null), false),
      'an empty id': (contact(sourceId: ''), false),
      // The backend accepts it and answers with a second copy in the same
      // mailbox, counted against the same quota.
      'the person doing the forwarding': (contact(isCurrentUser: true), false),
      // Strict `== false`: without the flag there is no way to rule out
      // forwarding to oneself, and an absent row is a smaller failure than a
      // duplicate nobody asked for.
      'a backend that does not say who the user is': (contact(isCurrentUser: null), false),
    };
    cases.forEach((name, c) => expect(c.$1.canReceiveForwardedVoicemail, c.$2, reason: name));
  });

  test('the synthetic prefixes are the ones the model actually produces', () {
    // The predicate reads these off the model rather than repeating them, so
    // this pins the two halves together: a new branch in safeSourceId that
    // invents another prefix has to be declared here too.
    expect(ExternalContact.syntheticSourceIdPrefixes, ['number_', 'email_', 'hash_']);
    expect(const ExternalContact(number: '1001').safeSourceId, startsWith('number_'));
    expect(const ExternalContact(email: 'ada@example.test').safeSourceId, startsWith('email_'));
    expect(const ExternalContact(firstName: 'Ada').safeSourceId, startsWith('hash_'));
    expect(const ExternalContact(id: 'user-7').safeSourceId, 'user-7');
  });
}
