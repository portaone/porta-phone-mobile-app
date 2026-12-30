import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

void main() {
  late AppDatabase database;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());

    final contactsDao = database.contactsDao;
    final contactEmailsDao = database.contactEmailsDao;
    final contactPhonesDao = database.contactPhonesDao;

    await contactsDao.insertOnUniqueConflictUpdateContact(
      ContactDataCompanion(
        sourceType: Value(ContactSourceTypeEnum.local),
        sourceId: Value('source1'),
        firstName: Value(''),
        lastName: Value('Тарас Шевченко'),
        aliasName: Value('ТШ'),
      ),
    );

    await contactsDao.insertOnUniqueConflictUpdateContact(
      ContactDataCompanion(
        sourceType: Value(ContactSourceTypeEnum.local),
        sourceId: Value('source2'),
        firstName: Value(''),
        lastName: Value('Шевченко Кобзар'),
        aliasName: Value('ШК'),
      ),
    );

    await contactPhonesDao.insertOnUniqueConflictUpdateContactPhone(
      ContactPhoneDataCompanion(contactId: Value(1), number: Value('1234567890'), label: Value('Home')),
    );

    await contactPhonesDao.insertOnUniqueConflictUpdateContactPhone(
      ContactPhoneDataCompanion(contactId: Value(2), number: Value('1234567890'), label: Value('Home')),
    );

    await contactEmailsDao.insertOnUniqueConflictUpdateContactEmail(
      ContactEmailDataCompanion(contactId: Value(1), address: Value('taras@example.com'), label: Value('Personal')),
    );

    await contactEmailsDao.insertOnUniqueConflictUpdateContactEmail(
      ContactEmailDataCompanion(contactId: Value(2), address: Value('kobzar@example.com'), label: Value('Work')),
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('watchContactsWithPhones gives each visible contact its numbers, and follows changes', () async {
    final lists = database.contactsDao.watchContactsWithPhones().map(
      (rows) => {
        for (final (contact, phones) in rows) contact.sourceId: phones.map((p) => p.number).toList().join(','),
      },
    );
    expect(await lists.first, {'source1': '1234567890', 'source2': '1234567890'});

    await database.contactPhonesDao.insertOnUniqueConflictUpdateContactPhone(
      ContactPhoneDataCompanion(contactId: Value(1), number: Value('5550101'), label: Value('Work')),
    );
    expect((await lists.first)['source1'], '1234567890,5550101');
  });

  group('getContactByPhoneMatchedEnding', () {
    // Both seed contacts share phone "1234567890".
    test('an ending of a stored number matches', () async {
      // The national significant number is the case this lookup exists for:
      // the PBX prefixes a country code the local phonebook entry does not
      // carry, so the CDR number is "+380507259336" while the contact is saved
      // as "0507259336" - the repository extracts the NSN "507259336" and asks
      // for that ending.
      await database.contactsDao.insertOnUniqueConflictUpdateContact(
        ContactDataCompanion(
          sourceType: Value(ContactSourceTypeEnum.local),
          sourceId: Value('kyiv'),
          lastName: Value('Kyiv Local'),
        ),
      );
      await database.contactPhonesDao.insertOnUniqueConflictUpdateContactPhone(
        ContactPhoneDataCompanion(contactId: Value(3), number: Value('0507259336'), label: Value('Mobile')),
      );

      final cases = {'7890': '1234567890', '1234567890': '1234567890', '507259336': '0507259336'};

      for (final MapEntry(key: ending, value: number) in cases.entries) {
        final contact = await database.contactsDao.getContactByPhoneMatchedEnding(ending);

        expect(contact?.phones.map((phone) => phone.number), contains(number), reason: ending);
      }
      expect((await database.contactsDao.getContactByPhoneMatchedEnding('507259336'))!.contact.lastName, 'Kyiv Local');
    });

    test('a number that is not an ending of a stored one matches nothing and does not throw', () async {
      // "1234" IS in the stored number, at its start - and matching by
      // inclusion is what labelled a company main number with the name of an
      // employee whose extension was appended to it.
      for (final number in ['1234', '4567', '001234567890', '+99', '.*7890']) {
        expect(await database.contactsDao.getContactByPhoneMatchedEnding(number), isNull, reason: number);
      }
    });

    test('the reported scenario: a main number matches no extension holder', () async {
      // WT-1818 / PortaOne-32807 verbatim. The numbering plan is
      // <main number> + <extension>, so EVERY employee's number contains the
      // company main number 18667478647 - and the one that used to win was
      // whichever sorted first. The repository asks for the national
      // significant number, 8667478647.
      const extensions = {'186674786477003': 'Lowest Extension', '186674786477619': 'Other Extension'};
      var id = 2;
      for (final entry in extensions.entries) {
        id++;
        await database.contactsDao.insertOnUniqueConflictUpdateContact(
          ContactDataCompanion(
            sourceType: Value(ContactSourceTypeEnum.external),
            sourceId: Value(entry.key),
            lastName: Value(entry.value),
          ),
        );
        await database.contactPhonesDao.insertOnUniqueConflictUpdateContactPhone(
          ContactPhoneDataCompanion(contactId: Value(id), number: Value(entry.key), label: Value('Work')),
        );
      }

      expect(await database.contactsDao.getContactByPhoneMatchedEnding('8667478647'), isNull);
      expect(await database.contactsDao.getContactByPhoneMatchedEnding('18667478647'), isNull);

      // Each extension holder is still reachable by their own number, so the
      // fix narrowed the match rather than disabling it.
      for (final entry in extensions.entries) {
        final contact = await database.contactsDao.getContactByPhoneMatchedEnding(entry.key);
        expect(contact?.contact.lastName, entry.value);
      }
    });

    test('the matched contact comes back whole, not truncated to one row', () async {
      // The lookup limits the CONTACT, never the joined rows: a row limit would
      // leave the contact with a single phone and a single email.
      await database.contactsDao.insertOnUniqueConflictUpdateContact(
        ContactDataCompanion(
          sourceType: Value(ContactSourceTypeEnum.external),
          sourceId: Value('multi'),
          lastName: Value('Multi Phone'),
        ),
      );
      for (final number in ['5550001', '5550002']) {
        await database.contactPhonesDao.insertOnUniqueConflictUpdateContactPhone(
          ContactPhoneDataCompanion(contactId: Value(3), number: Value(number), label: Value('Work')),
        );
      }
      for (final address in ['multi.a@example.com', 'multi.b@example.com']) {
        await database.contactEmailsDao.insertOnUniqueConflictUpdateContactEmail(
          ContactEmailDataCompanion(contactId: Value(3), address: Value(address), label: Value('Work')),
        );
      }

      final contact = await database.contactsDao.getContactByPhoneMatchedEnding('5550001');

      expect(contact, isNotNull);
      expect(contact!.phones.map((p) => p.number), containsAll(['5550001', '5550002']));
      expect(contact.emails.length, 2);
    });
  });

  group('deleteContactBySourceWithCompatibility', () {
    test('Half contacts with sourceId == null and half with sourceId != null', () async {
      final contactsDao = database.contactsDao;

      // Insert mixed contacts
      await contactsDao.insertOnUniqueConflictUpdateContact(
        ContactDataCompanion(
          sourceType: Value(ContactSourceTypeEnum.external),
          sourceId: Value(null),
          firstName: Value('John'),
          lastName: Value('Doe'),
        ),
      );

      await contactsDao.insertOnUniqueConflictUpdateContact(
        ContactDataCompanion(
          sourceType: Value(ContactSourceTypeEnum.external),
          sourceId: Value('source1'),
          firstName: Value('Jane'),
          lastName: Value('Smith'),
        ),
      );

      // Delete contacts with sourceId == null
      final deletedCount1 = await contactsDao.deleteContactBySource(ContactSourceTypeEnum.external, null);

      // Verify partial deletion
      expect(deletedCount1, 1);
      final remainingContacts = await contactsDao.getAllContacts(ContactSourceTypeEnum.external);
      expect(remainingContacts.length, 1);
      expect(remainingContacts.first.contact.sourceId, 'source1');

      // Delete contacts with sourceId != null
      final deletedCount2 = await contactsDao.deleteContactBySource(ContactSourceTypeEnum.external, 'source1');

      // Verify complete deletion
      expect(deletedCount2, 1);
      final finalContacts = await contactsDao.getAllContacts(ContactSourceTypeEnum.external);
      expect(finalContacts, isEmpty);
    });
  });

  group('ContactKindTypeEnum Tests', () {
    test('getAllContacts filters based on kind', () async {
      final initialVisibleContacts = await database.contactsDao.getAllContacts(null);
      final initialVisibleCount = initialVisibleContacts.length;

      await database.contactsDao.insertOnUniqueConflictUpdateContact(
        ContactDataCompanion(
          sourceType: Value(ContactSourceTypeEnum.local),
          firstName: Value('Abi'),
          lastName: Value('Gail'),
          kind: Value(ContactKindTypeEnum.visible),
        ),
      );

      await database.contactsDao.insertOnUniqueConflictUpdateContact(
        ContactDataCompanion(
          sourceType: Value(ContactSourceTypeEnum.local),
          firstName: Value('Davis'),
          lastName: Value('Charles'),
          kind: Value(ContactKindTypeEnum.service),
        ),
      );

      final visibleContacts = await database.contactsDao.getAllContacts(null);
      expect(visibleContacts.length, initialVisibleCount + 1);
      final abiContact = visibleContacts.firstWhere((c) => c.contact.firstName == 'Abi');
      expect(abiContact.contact.kind, ContactKindTypeEnum.visible);

      final serviceContacts = await database.contactsDao.getAllContacts(null, kind: ContactKindTypeEnum.service);
      expect(serviceContacts.length, 1);
      expect(serviceContacts.first.contact.firstName, 'Davis');
      expect(serviceContacts.first.contact.kind, ContactKindTypeEnum.service);
    });
  });

  group('phone-number lookups - local vs external number collision', () {
    // A local phonebook contact and an external/PBX contact share the SAME phone
    // number. Without an explicit ORDER BY the winner is left to SQLite's
    // unspecified row order (platform/data dependent). Ordering by sourceType DESC
    // makes the external (PBX) entry win deterministically across every lookup
    // method, regardless of insertion order.
    Future<void> setupCollision({required bool localFirst}) async {
      final dao = database.contactsDao;
      final phonesDao = database.contactPhonesDao;

      Future<void> addLocal() async {
        final c = await dao.insertOnUniqueConflictUpdateContact(
          ContactDataCompanion(
            sourceType: Value(ContactSourceTypeEnum.local),
            sourceId: Value('local-4'),
            firstName: Value('Local Contact 4'),
            aliasName: Value('Local Contact 4'),
          ),
        );
        await phonesDao.insertOnUniqueConflictUpdateContactPhone(
          ContactPhoneDataCompanion(contactId: Value(c.id), number: Value('4'), label: Value('mobile')),
        );
      }

      Future<void> addExternal() async {
        final c = await dao.insertOnUniqueConflictUpdateContact(
          ContactDataCompanion(
            sourceType: Value(ContactSourceTypeEnum.external),
            sourceId: Value('ext-4'),
            aliasName: Value('Dima4'),
          ),
        );
        await phonesDao.insertOnUniqueConflictUpdateContactPhone(
          ContactPhoneDataCompanion(contactId: Value(c.id), number: Value('4'), label: Value('ext')),
        );
      }

      if (localFirst) {
        await addLocal();
        await addExternal();
      } else {
        await addExternal();
        await addLocal();
      }
    }

    // Sanity: prove a REAL collision exists (both a local and an external
    // contact carry number "4") so a passing winner-assertion is not a false
    // negative caused by one side failing to insert.
    Future<void> assertRealCollision() async {
      final all = await database.contactsDao.getAllContacts(null);
      final withNumber4 = all.where((c) => c.phones.any((p) => p.number == '4')).toList();
      expect(withNumber4.length, 2, reason: 'both local + external must carry number 4');
      expect(
        withNumber4.any(
          (c) => c.contact.sourceType == ContactSourceTypeEnum.local && c.contact.aliasName == 'Local Contact 4',
        ),
        isTrue,
      );
      expect(
        withNumber4.any(
          (c) => c.contact.sourceType == ContactSourceTypeEnum.external && c.contact.aliasName == 'Dima4',
        ),
        isTrue,
      );
    }

    // Every lookup path touched by the ORDER BY fix must prefer the external
    // (PBX) contact on a collision - exact-number and matched-ending. The watch
    // of the exact number reads the same winning-contact query as its get.
    final lookups = <String, Future<FullContactData?> Function()>{
      'getContactByPhoneNumber': () => database.contactsDao.getContactByPhoneNumber('4'),
      'getContactByPhoneMatchedEnding': () => database.contactsDao.getContactByPhoneMatchedEnding('4'),
    };

    for (final entry in lookups.entries) {
      for (final localFirst in [true, false]) {
        test('${entry.key} prefers external (local-first=$localFirst)', () async {
          await setupCollision(localFirst: localFirst);
          await assertRealCollision();

          final contact = await entry.value();

          expect(contact, isNotNull);
          expect(
            contact!.contact.sourceType,
            ContactSourceTypeEnum.external,
            reason: 'external (PBX) should win on collision',
          );
          expect(contact.contact.aliasName, 'Dima4');
        });
      }
    }
  });

  group('ContactPhonesDao', () {
    late int contactId;

    setUp(() async {
      final contact = await database.contactsDao.insertOnUniqueConflictUpdateContact(
        ContactDataCompanion(
          sourceType: Value(ContactSourceTypeEnum.external),
          sourceId: Value('did_test'),
          firstName: Value('Alice'),
        ),
      );
      contactId = contact.id;
    });

    test(
      'a number is unique per (number, label, contact_id): another label is a second row, the same triple updates in place',
      () async {
        final dao = database.contactPhonesDao;

        // DID-only scenario: the same number under two labels.
        await dao.insertContactPhonesBatch([
          ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('16042000002'), label: Value('number')),
          ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('16042000002'), label: Value('sms')),
        ]);

        var phones = await dao.getContactPhonesByContactId(contactId);

        expect(phones.length, 2);
        expect(phones.any((p) => p.label == 'number'), isTrue);
        expect(phones.any((p) => p.label == 'sms'), isTrue);

        await dao.insertOnUniqueConflictUpdateContactPhone(
          ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('16042000002'), label: Value('number')),
        );

        phones = await dao.getContactPhonesByContactId(contactId);

        expect(phones.length, 2);
        expect(phones.where((p) => p.number == '16042000002' && p.label == 'number'), hasLength(1));
      },
    );

    test('deleteOtherContactPhonesOfContactId with empty list removes all phones', () async {
      final dao = database.contactPhonesDao;

      await dao.insertContactPhonesBatch([
        ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('1601'), label: Value('ext')),
        ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('16042000001'), label: Value('number')),
      ]);

      await dao.deleteOtherContactPhonesOfContactId(contactId, []);

      final phones = await dao.getContactPhonesByContactId(contactId);
      expect(phones, isEmpty);
    });

    test('deleteOtherContactPhonesOfContactId keeps only matching (number, label) pairs', () async {
      final dao = database.contactPhonesDao;

      await dao.insertContactPhonesBatch([
        ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('1601'), label: Value('ext')),
        ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('16042000001'), label: Value('number')),
        ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('16042000001'), label: Value('sms')),
        ContactPhoneDataCompanion(
          contactId: Value(contactId),
          number: Value('99900099907'),
          label: Value('additional'),
        ),
        ContactPhoneDataCompanion(contactId: Value(contactId), number: Value('99900099907'), label: Value('sms')),
      ]);

      // Simulate role change: additional is removed, sms for 99900099907 stays
      await dao.deleteOtherContactPhonesOfContactId(contactId, [
        (number: '1601', label: 'ext'),
        (number: '16042000001', label: 'number'),
        (number: '16042000001', label: 'sms'),
        (number: '99900099907', label: 'sms'),
      ]);

      final phones = await dao.getContactPhonesByContactId(contactId);
      expect(phones.length, 4);
      expect(phones.any((p) => p.number == '99900099907' && p.label == 'additional'), isFalse);
      expect(phones.any((p) => p.number == '99900099907' && p.label == 'sms'), isTrue);
    });
  });
}
