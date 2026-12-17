import 'package:test/test.dart';

import 'package:app_database/app_database.dart';
import 'package:app_database/src/daos/contact_search.dart';

void main() {
  var nextId = 0;

  FullContactData contact({
    String? firstName,
    String? lastName,
    String? aliasName,
    List<String> numbers = const [],
    List<String> emails = const [],
  }) {
    final id = ++nextId;
    return FullContactData(
      contact: ContactData(
        id: id,
        sourceType: ContactSourceTypeEnum.external,
        kind: ContactKindTypeEnum.visible,
        firstName: firstName,
        lastName: lastName,
        aliasName: aliasName,
      ),
      phones: [
        for (final number in numbers)
          ContactPhoneData(id: id * 10 + numbers.indexOf(number), number: number, label: 'ext', contactId: id),
      ],
      emails: [
        for (final email in emails)
          ContactEmailData(id: id * 10 + emails.indexOf(email), address: email, label: 'work', contactId: id),
      ],
      favorites: [],
      presenceInfo: [],
      dialogInfo: [],
      sipSubscriptions: [],
    );
  }

  ContactSearchMatch? matchOf(String query, FullContactData data) => ContactSearch(query.split(' ')).matchOf(data);

  test('a word is found at the best place that carries it', () {
    final cases = <(String, String, FullContactData), ContactSearchMatch?>{
      // At the start of the first name, the last name or the alias.
      ('first name', 'ann', contact(firstName: 'Anna', lastName: 'Kovalenko')): ContactSearchMatch.nameStart,
      ('last name', 'kov', contact(firstName: 'Anna', lastName: 'Kovalenko')): ContactSearchMatch.nameStart,
      ('alias', 'boss', contact(firstName: 'Anna', aliasName: 'Boss')): ContactSearchMatch.nameStart,
      // At the start of a later word of a name.
      ('later word', 'mar', contact(firstName: 'Anna Maria')): ContactSearchMatch.nameWordStart,
      ('after a hyphen', 'kov', contact(lastName: 'Petrenko-Kovalenko')): ContactSearchMatch.nameWordStart,
      ('after a bracket', 'hq', contact(lastName: 'Acme (HQ)')): ContactSearchMatch.nameWordStart,
      ('inside a name', 'val', contact(lastName: 'Kovalenko')): ContactSearchMatch.insideName,
      ('number', '2002', contact(firstName: 'Anna', numbers: ['2001', '2002'])): ContactSearchMatch.number,
      ('email', 'example', contact(firstName: 'Anna', emails: ['anna@example.com'])): ContactSearchMatch.email,
      ('nowhere', 'zzz', contact(firstName: 'Anna', numbers: ['2001'], emails: ['anna@example.com'])): null,
      ('best place wins', 'anna', contact(firstName: 'Anna', emails: ['anna@example.com'])):
          ContactSearchMatch.nameStart,
      ('padded name', 'anna', contact(firstName: '  Anna')): ContactSearchMatch.nameStart,
      ('empty first name', 'kov', contact(firstName: '', lastName: 'Kovalenko')): ContactSearchMatch.nameStart,
      ('empty names', 'kov', contact(firstName: '', lastName: '')): null,
      ('Cyrillic case', 'ШЕВ', contact(lastName: 'Шевченко')): ContactSearchMatch.nameStart,
      // A word is compared as typed, not as a pattern.
      ('not a pattern', '.*', contact(firstName: 'Anna')): null,
      ('pattern characters as typed', 'c++', contact(lastName: 'C++ Developer')): ContactSearchMatch.nameStart,
      // Several words: every word has to be found, and a contact is as relevant as its weakest word,
      // which may be in a different field.
      ('every word found', 'anna kov', contact(firstName: 'Anna', lastName: 'Kovalenko')): ContactSearchMatch.nameStart,
      ('a word missing', 'anna kov', contact(firstName: 'Anna', lastName: 'Bondar')): null,
      ('weakest word', 'anna kov', contact(firstName: 'Anna', lastName: 'Bondar', emails: ['kov@example.com'])):
          ContactSearchMatch.email,
      ('different fields', 'anna 2002', contact(firstName: 'Anna', numbers: ['2002'])): ContactSearchMatch.number,
    };

    for (final MapEntry(key: (name, query, data), value: expected) in cases.entries) {
      expect(matchOf(query, data), expected, reason: name);
    }
  });

  group('the list a search returns', () {
    test('is ordered by relevance and keeps the incoming order inside one', () {
      final byEmail = contact(firstName: 'Adam', emails: ['kov@example.com']);
      final inside = contact(firstName: 'Bohdan', lastName: 'Makovsky');
      final startB = contact(firstName: 'Kovalenko B');
      final byNumber = contact(firstName: 'Dmytro', numbers: ['kov1']);
      final wordStart = contact(firstName: 'Ivan Kovalenko');
      final startA = contact(firstName: 'Kovalenko A');

      final ranked = ContactSearch(['kov']).rank([byEmail, inside, startB, byNumber, wordStart, startA]);

      expect(ranked, [startB, startA, wordStart, inside, byNumber, byEmail]);
    });

    test('keeps a contact that does not answer the query, at the end', () {
      final unrelated = contact(firstName: 'Zoya');
      final found = contact(firstName: 'Anna', emails: ['kov@example.com']);

      expect(ContactSearch(['kov']).rank([unrelated, found]), [found, unrelated]);
    });

    test('puts the earlier position in the name first inside one relevance', () {
      final late = contact(firstName: 'Oleksandr', lastName: 'Makovsky');
      final early = contact(firstName: 'Petro', lastName: 'Akovsky');
      final alias = contact(firstName: 'Zoya', lastName: 'Bondar', aliasName: 'Kovcheh');

      // "kov" sits at 12 in "oleksandr makovsky", at 7 in "petro akovsky" and opens the alias.
      expect(ContactSearch(['kov']).rank([late, early, alias]), [alias, early, late]);
    });

    test('takes the latest position among the words of the query', () {
      final wide = contact(firstName: 'Anna', lastName: 'Kovalenko-Bondar');
      final tight = contact(firstName: 'Anna', lastName: 'Bondar');

      expect(ContactSearch(['anna', 'bon']).rank([wide, tight]), [tight, wide]);
    });

    test('is the whole list for a query with no words', () {
      final contacts = [contact(firstName: 'Anna'), contact(firstName: 'Zoya')];

      expect(ContactSearch(['', '']).rank(contacts), contacts);
    });
  });
}
