import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

final _kCreatedTime = DateTime(2024, 1, 1);

CallLogEntry _makeEntry({String number = '555024', String? username}) => CallLogEntry(
  id: 1,
  direction: CallDirection.incoming,
  number: number,
  video: false,
  createdTime: _kCreatedTime,
  username: username,
);

Contact _makeContact({String? aliasName, String? firstName, String? lastName}) => Contact(
  id: 1,
  sourceType: ContactSourceType.local,
  kind: ContactKind.visible,
  aliasName: aliasName,
  firstName: firstName,
  lastName: lastName,
);

void main() {
  test('Recent.name: contact name, then username, then number', () {
    final cases = <(String, String?, Contact?, String)>[
      ('no contact, username null falls back to number', null, null, '555024'),
      ('no contact, username empty falls back to number', '', null, '555024'),
      ('no contact, username non-empty is the name', 'John', null, 'John'),
      ('no contact, whitespace-only username is not empty, so kept', ' ', null, ' '),
      ('contact aliasName wins over username', 'John', _makeContact(aliasName: 'Alias'), 'Alias'),
      ('contact aliasName wins even when username is empty', '', _makeContact(aliasName: 'Alias'), 'Alias'),
      ('contact firstName + lastName combined', null, _makeContact(firstName: 'John', lastName: 'Doe'), 'John Doe'),
      ('contact firstName only', null, _makeContact(firstName: 'John'), 'John'),
      ('nameless contact + username non-empty is the username', 'John', _makeContact(), 'John'),
      ('nameless contact + username empty falls back to number', '', _makeContact(), '555024'),
      ('nameless contact + username null falls back to number', null, _makeContact(), '555024'),
    ];
    for (final (reason, username, contact, expected) in cases) {
      final recent = Recent(
        callLogEntry: _makeEntry(username: username),
        contact: contact,
      );

      expect(recent.name, expected, reason: reason);
    }
  });
}
