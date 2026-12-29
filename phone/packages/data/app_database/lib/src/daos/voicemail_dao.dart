import 'package:drift/drift.dart';
import 'package:app_database/src/app_database.dart';

part 'voicemail_dao.g.dart';

@DriftAccessor(tables: [VoicemailTable, ContactsTable])
class VoicemailDao extends DatabaseAccessor<AppDatabase> with _$VoicemailDaoMixin {
  VoicemailDao(super.db);

  Future<List<VoicemailData>> getAllVoicemails() => select(voicemailTable).get();

  Future<VoicemailData?> getVoicemailById(String id) {
    return (select(voicemailTable)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<void> insertVoicemail(Insertable<VoicemailData> voicemail) => into(voicemailTable).insert(voicemail);

  /// Stores what a listing says about a message.
  ///
  /// A field that is null in [voicemail] is left as it is stored: an upsert
  /// writes no nulls. A listing never carries the text of a message, so this is
  /// what keeps a text already read ([VoicemailTable.transcription]) through
  /// every refresh.
  Future<void> insertOrUpdateVoicemail(VoicemailData voicemail) =>
      into(voicemailTable).insertOnConflictUpdate(voicemail);

  Future<void> updateVoicemail(VoicemailDataCompanion voicemail) {
    return (update(voicemailTable)..where((tbl) => tbl.id.equals(voicemail.id.value))).write(voicemail);
  }

  Future<int> deleteVoicemail(Insertable<VoicemailData> voicemail) => delete(voicemailTable).delete(voicemail);

  Future<int> deleteVoicemailById(String id) {
    return (delete(voicemailTable)..where((tbl) => tbl.id.equals(id))).go();
  }

  Future<int> deleteAllVoicemails() => delete(voicemailTable).go();

  /// Deletes every stored voicemail whose id is not in [ids].
  ///
  /// This is how a listing that is known to be complete removes what the
  /// mailbox no longer has - a message deleted from another device, or moved to
  /// the trash there, since a trashed message leaves the inbox listing
  /// entirely. An empty [ids] therefore clears the table rather than doing
  /// nothing: it means the mailbox reported no messages at all.
  Future<int> deleteVoicemailsNotIn(Iterable<String> ids) {
    final keep = ids.toList();
    if (keep.isEmpty) return deleteAllVoicemails();

    return (delete(voicemailTable)..where((tbl) => tbl.id.isNotIn(keep))).go();
  }

  Stream<List<VoicemailData>> watchAllVoicemails() => select(voicemailTable).watch();

  /// Watches how many voicemails are still unread.
  ///
  /// Counted in the database, over the voicemail table alone. A caller that
  /// needs only the number must not hold [watchVoicemailsWithContacts] open:
  /// that query joins the contact tables, so drift re-runs it - collapsing its
  /// rows and rebuilding the whole list - on any write to those tables, to
  /// answer a question about none of it.
  Stream<int> watchUnreadVoicemailsCount() {
    final unread = voicemailTable.id.count();
    final query = selectOnly(voicemailTable)
      ..addColumns([unread])
      ..where(voicemailTable.seen.equals(false));

    return query.map((row) => row.read(unread) ?? 0).watchSingle();
  }

  Stream<VoicemailData?> watchVoicemailById(String id) {
    return (select(voicemailTable)..where((tbl) => tbl.id.equals(id))).watchSingleOrNull();
  }

  Future<List<VoicemailWithContact>> getVoicemailsWithContacts() async {
    final rows = await _voicemailsWithContactsQuery().get();
    return _withContactPhones(_collapseVoicemailRows(rows));
  }

  Stream<List<VoicemailWithContact>> watchVoicemailsWithContacts() {
    return _voicemailsWithContactsQuery().watch().asyncMap((rows) => _withContactPhones(_collapseVoicemailRows(rows)));
  }

  /// Gives each contact found its numbers.
  ///
  /// The join matches a contact through the one number the message came from,
  /// which is enough to find the contact and not enough to name it: a contact
  /// without a name is titled by its extension or its main number, and those
  /// are other rows. One query for all the contacts on the list, rather than a
  /// wider join that would multiply every message by its sender's numbers.
  ///
  /// The join watches the phones table, so a number added or changed runs this
  /// again.
  Future<List<VoicemailWithContact>> _withContactPhones(List<VoicemailWithContact> items) async {
    final contactIds = {for (final item in items) ?item.contact?.id};
    if (contactIds.isEmpty) return items;

    final phones = await (select(db.contactPhonesTable)..where((t) => t.contactId.isIn(contactIds))).get();
    final byContact = <int, List<ContactPhoneData>>{};
    for (final phone in phones) {
      byContact.putIfAbsent(phone.contactId, () => []).add(phone);
    }

    return [
      for (final item in items)
        VoicemailWithContact(
          voicemail: item.voicemail,
          contact: item.contact,
          contactPhones: byContact[item.contact?.id] ?? const [],
        ),
    ];
  }

  JoinedSelectStatement _voicemailsWithContactsQuery() {
    final voicemail = voicemailTable;
    final contactPhones = db.contactPhonesTable;
    final contacts = db.contactsTable;

    return select(voicemail).join([
        leftOuterJoin(contactPhones, contactPhones.number.equalsExp(voicemail.sender)),
        leftOuterJoin(contacts, contacts.id.equalsExp(contactPhones.contactId)),
      ])
      // Newest first by the message's own date, not by rowId: a message that
      // arrives after the first sync is stored last, and the mailbox does not
      // hand over forwarded messages in the order of their dates either. The
      // date is the server's ISO 8601 UTC string, so it sorts as text. rowId
      // only keeps messages of one date in a stable order.
      //
      // The trailing source-priority term is a per-voicemail tie-break so a
      // sender number shared by a local and an external (PBX) contact
      // resolves to the external one (the first row kept by the collapse).
      ..orderBy([
        OrderingTerm.desc(voicemail.date),
        OrderingTerm.asc(voicemail.rowId),
        ...contacts.sourcePriorityOrder(),
      ]);
  }

  /// The contact join yields one row per matching contact; keep exactly one
  /// entry per voicemail, letting the ordering above pick the winner.
  List<VoicemailWithContact> _collapseVoicemailRows(List<TypedResult> rows) {
    final byId = <String, VoicemailWithContact>{};

    for (final row in rows) {
      final voicemail = row.readTable(voicemailTable);
      byId.putIfAbsent(
        voicemail.id,
        () => VoicemailWithContact(voicemail: voicemail, contact: row.readTableOrNull(db.contactsTable)),
      );
    }

    return byId.values.toList();
  }
}

class VoicemailWithContact {
  final VoicemailData voicemail;
  final ContactData? contact;

  /// Every number of [contact], empty when there is none.
  final List<ContactPhoneData> contactPhones;

  VoicemailWithContact({required this.voicemail, this.contact, this.contactPhones = const []});
}
