import 'package:drift/drift.dart';
import 'package:app_database/src/app_database.dart';
import 'package:app_database/src/daos/contact_search.dart';

part 'contacts_dao.g.dart';

class FullContactData {
  FullContactData({
    required this.contact,
    required this.phones,
    required this.emails,
    required this.favorites,
    required this.presenceInfo,
    required this.dialogInfo,
    required this.sipSubscriptions,
  });

  final ContactData contact;
  final List<ContactPhoneData> phones;
  final List<ContactEmailData> emails;
  final List<FavoriteV2Data> favorites;
  final List<PresenceInfoData> presenceInfo;
  final List<DialogInfoData> dialogInfo;
  final List<SipSubscriptionData> sipSubscriptions;
}

@DriftAccessor(
  tables: [
    ContactsTable,
    ContactPhonesTable,
    ContactEmailsTable,
    FavoritesTable,
    FavoritesV2Table,
    PresenceInfoTable,
    DialogInfoTable,
    SipSubscriptionsTable,
  ],
)
class ContactsDao extends DatabaseAccessor<AppDatabase> with _$ContactsDaoMixin {
  ContactsDao(super.db);

  SimpleSelectStatement<$ContactsTableTable, ContactData> _selectAllContacts({
    ContactSourceTypeEnum? sourceType,
    ContactKindTypeEnum? kind = ContactKindTypeEnum.visible,
  }) => select(contactsTable)
    ..where((t) {
      Expression<bool> predicate = const Constant(true);

      if (sourceType != null) {
        predicate &= t.sourceType.equals(sourceType.index);
      }

      if (kind != null) {
        predicate &= t.kind.equals(kind.index);
      }

      return predicate;
    });

  SimpleSelectStatement<$ContactsTableTable, ContactData> _selectBySource(
    ContactSourceTypeEnum sourceType,
    String sourceId,
  ) => (select(contactsTable)..where((t) => t.sourceType.equalsValue(sourceType) & t.sourceId.equals(sourceId)));

  /// The stored number IS [number].
  Expression<bool> _phoneIs(String number) => contactPhonesTable.number.equals(number);

  /// The stored number ENDS WITH [number]: its last characters are exactly it.
  ///
  /// Deliberately not a regular expression. A pattern here is evaluated with
  /// `RegExp.hasMatch`, which SEARCHES, so an unanchored one silently means
  /// "contains" - and under a `<main number> + <extension>` numbering plan an
  /// employee's number contains the company main number as a prefix, which is
  /// how the main number came to be labelled with a colleague's name.
  Expression<bool> _phoneEndsWith(String number) => contactPhonesTable.number.substr(-number.length).equals(number);

  /// The contact carries [word]: a name of it, one of its numbers or one of
  /// its emails contains it, in any letter case.
  ///
  /// This is a condition on the CONTACT. Numbers and emails are asked as "the
  /// contact id is among the owners of a matching number" and never through
  /// the rows of the joined query: that query has one row per number and
  /// email of a contact, so a condition on its rows keeps only the rows that
  /// matched and hands the contact back without its other numbers.
  ///
  /// The two subqueries name nothing of the outer query on purpose. SQLite
  /// then works each out once; a subquery tied to the contact id (EXISTS ...
  /// WHERE contact_id = contacts.id) is run again for every contact and, with
  /// no index on contact_id, reads the whole table each time - measured at
  /// six to seven times the cost of reading the full list of 5000 contacts.
  Expression<bool> _carries(ContactSearchWord word) {
    Expression<bool> has(Expression<String> text) => text.regexp(word.pattern, caseSensitive: false);

    final ownersOfNumber = selectOnly(contactPhonesTable)
      ..addColumns([contactPhonesTable.contactId])
      ..where(has(contactPhonesTable.number));
    final ownersOfEmail = selectOnly(contactEmailsTable)
      ..addColumns([contactEmailsTable.contactId])
      ..where(has(contactEmailsTable.address));

    return has(contactsTable.lastName) |
        has(contactsTable.firstName) |
        has(contactsTable.aliasName) |
        contactsTable.id.isInQuery(ownersOfNumber) |
        contactsTable.id.isInQuery(ownersOfEmail);
  }

  /// Resolves [phoneMatch] to the single winning contact id, respecting
  /// external-over-local source priority.
  ///
  /// The limit belongs here, on the contact, and never on the outer joined
  /// query: SQL LIMIT counts ROWS, and the outer query has one row per phone,
  /// email and favorite of the contact, so a row limit would hand back a
  /// contact truncated to a single phone and a single email.
  BaseSelectStatement _winningContactId(Expression<bool> phoneMatch) {
    return selectOnly(contactsTable)
      ..addColumns([contactsTable.id])
      ..join([innerJoin(contactPhonesTable, contactPhonesTable.contactId.equalsExp(contactsTable.id))])
      ..where(phoneMatch)
      ..orderBy(contactsTable.sourcePriorityOrder())
      ..limit(1);
  }

  /// The full data of the one contact [phoneMatch] resolves to.
  JoinedSelectStatement _selectWinningContact(Expression<bool> phoneMatch) =>
      _joinFullData(select(contactsTable))..where(contactsTable.id.isInQuery(_winningContactId(phoneMatch)));

  FullContactData? _gatherSingleContact(List<TypedResult> rows) {
    if (rows.isEmpty) return null;
    ContactData contact = rows.first.readTable(contactsTable);
    List<ContactPhoneData> phones = [];
    List<ContactEmailData> emails = [];
    List<FavoriteV2Data> favorites = [];
    List<PresenceInfoData> presenceInfo = [];
    List<DialogInfoData> dialogInfo = [];
    List<SipSubscriptionData> sipSubscriptions = [];

    for (final row in rows) {
      final phone = row.readTableOrNull(contactPhonesTable);
      final email = row.readTableOrNull(contactEmailsTable);
      final favorite = row.readTableOrNull(favoritesV2Table);
      final presence = row.readTableOrNull(presenceInfoTable);
      final dialog = row.readTableOrNull(dialogInfoTable);
      final sipSubscription = row.readTableOrNull(sipSubscriptionsTable);

      if (phone != null && !phones.contains(phone)) phones.add(phone);
      if (email != null && !emails.contains(email)) emails.add(email);
      if (favorite != null && !favorites.contains(favorite)) favorites.add(favorite);
      if (presence != null && !presenceInfo.contains(presence)) presenceInfo.add(presence);
      if (dialog != null && !dialogInfo.contains(dialog)) dialogInfo.add(dialog);
      if (sipSubscription != null && !sipSubscriptions.contains(sipSubscription)) sipSubscriptions.add(sipSubscription);
    }

    return FullContactData(
      contact: contact,
      phones: phones,
      emails: emails,
      favorites: favorites,
      presenceInfo: presenceInfo,
      dialogInfo: dialogInfo,
      sipSubscriptions: sipSubscriptions,
    );
  }

  List<FullContactData> _gatherMultipleContacts(List<TypedResult> rows) {
    final Map<int, FullContactData> contactMap = {};

    for (final row in rows) {
      final contact = row.readTable(contactsTable);
      final phone = row.readTableOrNull(contactPhonesTable);
      final email = row.readTableOrNull(contactEmailsTable);
      final favorite = row.readTableOrNull(favoritesV2Table);
      final presenceInfo = row.readTableOrNull(presenceInfoTable);
      final dialogInfo = row.readTableOrNull(dialogInfoTable);
      final sipSubscription = row.readTableOrNull(sipSubscriptionsTable);
      final contactWithPhonesAndEmails = contactMap.putIfAbsent(
        contact.id,
        () => FullContactData(
          contact: contact,
          phones: [],
          emails: [],
          favorites: [],
          presenceInfo: [],
          dialogInfo: [],
          sipSubscriptions: [],
        ),
      );

      if (phone != null && !contactWithPhonesAndEmails.phones.contains(phone)) {
        contactWithPhonesAndEmails.phones.add(phone);
      }

      if (email != null && !contactWithPhonesAndEmails.emails.contains(email)) {
        contactWithPhonesAndEmails.emails.add(email);
      }

      if (favorite != null && !contactWithPhonesAndEmails.favorites.contains(favorite)) {
        contactWithPhonesAndEmails.favorites.add(favorite);
      }

      if (presenceInfo != null && !contactWithPhonesAndEmails.presenceInfo.contains(presenceInfo)) {
        contactWithPhonesAndEmails.presenceInfo.add(presenceInfo);
      }

      if (dialogInfo != null && !contactWithPhonesAndEmails.dialogInfo.contains(dialogInfo)) {
        contactWithPhonesAndEmails.dialogInfo.add(dialogInfo);
      }

      if (sipSubscription != null && !contactWithPhonesAndEmails.sipSubscriptions.contains(sipSubscription)) {
        contactWithPhonesAndEmails.sipSubscriptions.add(sipSubscription);
      }
    }

    return contactMap.values.toList();
  }

  JoinedSelectStatement _joinFullData(SimpleSelectStatement select, {bool includeSipSubscriptions = false}) {
    return select.join([
      leftOuterJoin(contactPhonesTable, contactPhonesTable.contactId.equalsExp(contactsTable.id)),
      leftOuterJoin(contactEmailsTable, contactEmailsTable.contactId.equalsExp(contactsTable.id)),
      leftOuterJoin(
        favoritesV2Table,
        favoritesV2Table.number.equalsExp(contactPhonesTable.number) &
            (favoritesV2Table.sourceType.equalsValue(FavoriteSourceTypeData.pbx) &
                    contactsTable.sourceType.equalsValue(ContactSourceTypeEnum.external) |
                favoritesV2Table.sourceType.equalsValue(FavoriteSourceTypeData.device) &
                    contactsTable.sourceType.equalsValue(ContactSourceTypeEnum.local)),
      ),
      leftOuterJoin(presenceInfoTable, presenceInfoTable.number.equalsExp(contactPhonesTable.number)),
      leftOuterJoin(dialogInfoTable, dialogInfoTable.entityNumber.equalsExp(contactPhonesTable.number)),
      if (includeSipSubscriptions)
        leftOuterJoin(sipSubscriptionsTable, sipSubscriptionsTable.number.equalsExp(contactPhonesTable.number)),
    ]);
  }

  Future<FullContactData?> getContactByPhoneNumber(String number) =>
      _selectWinningContact(_phoneIs(number)).get().then(_gatherSingleContact);

  Stream<FullContactData?> watchContact(int id, {bool includeSipSubscriptions = false}) {
    final s = (select(contactsTable)..where((t) => t.id.equals(id)));
    final query = _joinFullData(s, includeSipSubscriptions: includeSipSubscriptions);
    return query.watch().map(_gatherSingleContact);
  }

  Future<FullContactData?> getContactBySource(ContactSourceTypeEnum sourceType, String sourceId) {
    final query = _joinFullData(_selectBySource(sourceType, sourceId));
    return query.get().then(_gatherSingleContact);
  }

  Stream<FullContactData?> watchContactBySource(ContactSourceTypeEnum sourceType, String sourceId) {
    final query = _joinFullData(_selectBySource(sourceType, sourceId));
    return query.watch().map(_gatherSingleContact);
  }

  Stream<FullContactData?> watchContactByPhoneNumber(String number) =>
      _selectWinningContact(_phoneIs(number)).watch().map(_gatherSingleContact);

  Future<FullContactData?> getContactByPhoneMatchedEnding(String number) =>
      _selectWinningContact(_phoneEndsWith(number)).get().then(_gatherSingleContact);

  Future<List<FullContactData>> getAllContacts(
    ContactSourceTypeEnum? sourceType, {
    ContactKindTypeEnum kind = ContactKindTypeEnum.visible,
  }) async {
    final query = _joinFullData(_selectAllContacts(sourceType: sourceType, kind: kind));
    final rows = await query.get();
    return _gatherMultipleContacts(rows);
  }

  /// Every visible contact with its numbers and nothing else, kept up to date:
  /// what a search of conversations reads of a contact. Presence, dialogs and
  /// favorites are left out, so their frequent writes do not re-run it.
  Stream<List<(ContactData contact, List<ContactPhoneData> phones)>> watchContactsWithPhones() {
    final query = select(contactsTable).join([
      leftOuterJoin(contactPhonesTable, contactPhonesTable.contactId.equalsExp(contactsTable.id)),
    ])..where(contactsTable.kind.equalsValue(ContactKindTypeEnum.visible));

    // One row per number: gathered back into one entry per contact.
    return query.watch().map((rows) {
      final contacts = <int, (ContactData, List<ContactPhoneData>)>{};
      for (final row in rows) {
        final contact = row.readTable(contactsTable);
        final entry = contacts.putIfAbsent(contact.id, () => (contact, []));
        final phone = row.readTableOrNull(contactPhonesTable);
        if (phone != null) entry.$2.add(phone);
      }
      return contacts.values.toList();
    });
  }

  Stream<List<FullContactData>> watchAllContacts([
    Iterable<String>? searchBits,
    ContactSourceTypeEnum? sourceType,
    ContactKindTypeEnum kind = ContactKindTypeEnum.visible,
  ]) {
    final search = ContactSearch(searchBits ?? const []);

    // The database keeps the contacts that carry every word, so the rest of
    // the list is never read; the search then puts the kept ones in order.
    final contacts = _selectAllContacts(sourceType: sourceType, kind: kind);
    if (search.words.isNotEmpty) {
      contacts.where((_) => search.words.map(_carries).reduce((v, e) => v & e));
    }

    final query = _joinFullData(contacts);

    query.orderBy([
      OrderingTerm(
        expression: CaseWhenExpression(
          cases: [
            CaseWhen(contactsTable.aliasName.isNotNull(), then: contactsTable.aliasName.trim().collate(Collate.noCase)),
            CaseWhen(
              contactsTable.firstName.isNotNull() & contactsTable.lastName.isNotNull(),
              then:
                  contactsTable.firstName.trim().collate(Collate.noCase) +
                  const Constant(' ') +
                  contactsTable.lastName.trim().collate(Collate.noCase),
            ),
            CaseWhen(contactsTable.firstName.isNotNull(), then: contactsTable.firstName.trim().collate(Collate.noCase)),
            CaseWhen(contactsTable.lastName.isNotNull(), then: contactsTable.lastName.trim().collate(Collate.noCase)),
          ],
          orElse: contactPhonesTable.number,
        ),
      ),
    ]);

    return query.watch().map(_gatherMultipleContacts).map(search.rank);
  }

  Future<List<FullContactData>> getServiceContacts() async {
    return getAllContacts(null, kind: ContactKindTypeEnum.service);
  }

  Future<Set<String>> getContactsSourceIds(ContactSourceTypeEnum sourceType, {ContactKindTypeEnum? kind}) async {
    final query = selectOnly(contactsTable);
    query.addColumns([contactsTable.id, contactsTable.sourceId, contactsTable.sourceType]);
    query.where(contactsTable.sourceType.equals(sourceType.index));
    if (kind != null) {
      query.where(contactsTable.kind.equals(kind.index));
    }

    final rows = await query.get();
    return rows.map((row) => row.read(contactsTable.sourceId)).nonNulls.toSet();
  }

  Future<ContactData> insertOnUniqueConflictUpdateContact(Insertable<ContactData> contact) {
    return into(contactsTable).insertReturning(
      contact,
      onConflict: DoUpdate((old) => contact, target: [contactsTable.sourceType, contactsTable.sourceId]),
    );
  }

  Future<int> deleteContact(Insertable<ContactData> contact) => delete(contactsTable).delete(contact);

  Future<int> deleteContactBySource(ContactSourceTypeEnum sourceType, String? sourceId) {
    final query = delete(contactsTable)
      ..where((t) => t.sourceType.equalsValue(sourceType))
      ..where((t) => sourceId != null ? t.sourceId.equals(sourceId) : t.sourceId.isNull());

    return query.go();
  }

  Future<int> deleteContactsWithNullSourceId(ContactSourceTypeEnum sourceType) {
    return (delete(contactsTable)
          ..where((t) => t.sourceType.equals(sourceType.index))
          ..where((t) => t.sourceId.isNull()))
        .go();
  }

  Future<void> deleteContactsBySourceList(ContactSourceTypeEnum sourceType, Iterable<String> sourceIds) async {
    if (sourceIds.isEmpty) return;

    await (delete(contactsTable)
          ..where((t) => t.sourceType.equalsValue(sourceType))
          ..where((t) => t.sourceId.isIn(sourceIds)))
        .go();
  }
}
