import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/conference/room_contacts.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  final carol = Contact(id: 3, sourceType: ContactSourceType.local, kind: ContactKind.visible, firstName: 'Carol');

  late List<String> looked;
  late Map<String, Completer<Contact?>> pending;
  late int found;
  late RoomContacts contacts;

  setUp(() {
    looked = [];
    pending = {};
    found = 0;
    contacts = RoomContacts(
      lookup: (number) {
        looked.add(number);
        return (pending[number] = Completer<Contact?>()).future;
      },
      onFound: () => found++,
    );
  });

  test('each number is looked up once, and is known once its lookup ends', () async {
    contacts.look(['1003', null, '1004']);
    contacts.look(['1003']);

    expect(looked, ['1003', '1004'], reason: 'a room listed again asks nothing again');
    expect(contacts.of('1003'), isNull, reason: 'not before the lookup ends');

    pending['1003']!.complete(carol);
    pending['1004']!.complete(null);
    await pumpEventQueue();

    expect(contacts.of('1003'), carol);
    expect(contacts.of('1004'), isNull);
    expect(contacts.of(null), isNull);
    expect(found, 1, reason: 'the owner is told only of a contact found');
  });

  test('the end of the invitation forgets the contacts', () async {
    contacts.look(['1003']);
    pending['1003']!.complete(carol);
    await pumpEventQueue();
    expect(contacts.of('1003'), carol);

    contacts.clear();

    expect(contacts.of('1003'), isNull);
    contacts.look(['1003']);
    expect(looked, ['1003', '1003'], reason: 'the next invitation finds a changed contact again');
  });
}
