import 'package:drift/drift.dart';

import 'package:app_database/src/app_database.dart';

part 'attachments_dao.g.dart';

/// The files of messages: those of stored messages as the core sent them
/// (`message_attachments`), and those of messages not sent yet
/// (`outbox_attachments`), which is also the queue of the attachments outbox worker.
///
/// Attachments are read by a query of their own over the keys of a page of
/// messages, never joined to the messages: a join returns a row per
/// attachment and breaks the limit of the page.
@DriftAccessor(tables: [MessageAttachmentsTable, OutboxAttachmentsTable])
class AttachmentsDao extends DatabaseAccessor<AppDatabase> with _$AttachmentsDaoMixin {
  AttachmentsDao(super.db);

  // Attachments of stored messages

  /// The attachments of the messages [messageIds] of [kind], each message's
  /// in the order of their position.
  Future<List<MessageAttachmentData>> getOfMessages(ConversationKindEnum kind, Iterable<int> messageIds) {
    final ids = messageIds.toList();
    if (ids.isEmpty) return Future.value(const []);
    return (select(messageAttachmentsTable)
          ..where((t) => _messageIdOf(t, kind).isIn(ids))
          ..orderBy([(t) => OrderingTerm.asc(_messageIdOf(t, kind)), (t) => OrderingTerm.asc(t.position)]))
        .get();
  }

  /// The kind of every attachment of the stored messages, by its id, as the
  /// core named it. Two short columns of the whole table: for telling what
  /// the files kept on the device are, which are far fewer than a query by
  /// their ids could take at once.
  Future<Map<String, String>> getKinds() async {
    final query = selectOnly(messageAttachmentsTable)
      ..addColumns([messageAttachmentsTable.id, messageAttachmentsTable.kind]);
    final rows = await query.get();
    return {for (final row in rows) row.read(messageAttachmentsTable.id)!: row.read(messageAttachmentsTable.kind)!};
  }

  /// Makes [attachments] the attachments of the message [messageId] of
  /// [kind], as the core last sent them, and answers the ids of those it no
  /// longer has. To be called inside the transaction that stores the message,
  /// so a message is never read with the attachments of its earlier state.
  Future<List<String>> replaceOfMessage(
    ConversationKindEnum kind,
    int messageId,
    List<MessageAttachmentData> attachments,
  ) async {
    final stored =
        await (selectOnly(messageAttachmentsTable)
              ..addColumns([messageAttachmentsTable.id])
              ..where(_messageIdOf(messageAttachmentsTable, kind).equals(messageId)))
            .map((row) => row.read(messageAttachmentsTable.id)!)
            .get();
    if (stored.isEmpty && attachments.isEmpty) return const [];

    final kept = {for (final attachment in attachments) attachment.id};
    final removed = [
      for (final id in stored)
        if (!kept.contains(id)) id,
    ];
    if (removed.isNotEmpty) await (delete(messageAttachmentsTable)..where((t) => t.id.isIn(removed))).go();
    if (attachments.isNotEmpty) {
      await batch((batch) => batch.insertAllOnConflictUpdate(messageAttachmentsTable, attachments));
    }
    return removed;
  }

  /// The column that names the message of an attachment of [kind]: the three
  /// kinds of conversation keep their messages in tables of their own, and
  /// so their attachments in a key column each.
  static GeneratedColumn<int> _messageIdOf($MessageAttachmentsTableTable t, ConversationKindEnum kind) {
    return switch (kind) {
      ConversationKindEnum.chat => t.chatMessageId,
      ConversationKindEnum.sms => t.smsMessageId,
      ConversationKindEnum.groupMms => t.groupMmsMessageId,
    };
  }

  // Files of messages not sent yet

  /// Every file of every message not sent yet, oldest first and each message's
  /// in the order of their position: the queue as the attachments outbox worker reads it.
  Future<List<OutboxAttachmentData>> getOutbox() {
    return (select(outboxAttachmentsTable)..orderBy([
          (t) => OrderingTerm.asc(t.createdAt),
          (t) => OrderingTerm.asc(t.position),
          (t) => OrderingTerm.asc(t.id),
        ]))
        .get();
  }

  /// The files of the outbox entries [idKeys] of [kind], each entry's in the
  /// order of their position.
  Future<List<OutboxAttachmentData>> getOutboxOfEntries(ConversationKindEnum kind, Iterable<String> idKeys) {
    final keys = idKeys.toList();
    if (keys.isEmpty) return Future.value(const []);
    return (select(outboxAttachmentsTable)
          ..where((t) => _entryKeyOf(t, kind).isIn(keys))
          ..orderBy([(t) => OrderingTerm.asc(_entryKeyOf(t, kind)), (t) => OrderingTerm.asc(t.position)]))
        .get();
  }

  Future<OutboxAttachmentData?> getOutboxRow(String id) {
    return (select(outboxAttachmentsTable)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// Adds the rows of [rows] that are not there yet. One that is belongs to
  /// the attachments outbox worker and is left as it stands.
  Future<void> insertOutboxRows(List<OutboxAttachmentData> rows) async {
    if (rows.isEmpty) return;
    await batch((batch) => batch.insertAll(outboxAttachmentsTable, rows, mode: InsertMode.insertOrIgnore));
  }

  /// Writes [changes] to the row [id] alone, if it is still there, and answers
  /// the number of rows written, 0 or 1. The attachments outbox worker writes every stage
  /// with it: a row whose message was discarded meanwhile stays gone, and 0
  /// tells the worker to cut the stage.
  Future<int> updateOutboxRow(String id, OutboxAttachmentDataCompanion changes) {
    return (update(outboxAttachmentsTable)..where((t) => t.id.equals(id))).write(changes);
  }

  /// Removes the rows [ids]: the user took these files off a message not sent
  /// yet. A stage running on one finds its row gone and stops.
  Future<int> deleteOutboxRows(Iterable<String> ids) {
    final list = ids.toList();
    if (list.isEmpty) return Future.value(0);
    return (delete(outboxAttachmentsTable)..where((t) => t.id.isIn(list))).go();
  }

  /// Takes the uploads of the outbox entry [idKey] of [kind] back to be made
  /// again: the core no longer has them.
  ///
  /// Rows with no copy of their own (a forwarded attachment) keep their id: it
  /// names the original file, and there is nothing to upload in its place.
  Future<int> forgetUploadsOfEntry(ConversationKindEnum kind, String idKey) {
    return (update(outboxAttachmentsTable)..where((t) => _entryKeyOf(t, kind).equals(idKey) & t.sourcePath.isNotNull()))
        .write(const OutboxAttachmentDataCompanion(attachmentId: Value(null)));
  }

  /// Lets the files of the outbox entry [idKey] of [kind] be made again from
  /// the copies the app keeps: what was made of them, and what the core has
  /// of them, no longer counts. For a message whose files share one size and
  /// that got more files: each has another part of that size now, and a file
  /// made to fill the message would leave the new ones none.
  ///
  /// Rows with no copy of their own (a forwarded attachment) are left, as
  /// [forgetUploadsOfEntry] leaves them.
  Future<int> remakeOutboxOfEntry(ConversationKindEnum kind, String idKey) {
    return (update(
      outboxAttachmentsTable,
    )..where((t) => _entryKeyOf(t, kind).equals(idKey) & t.sourcePath.isNotNull())).write(
      const OutboxAttachmentDataCompanion(
        preparedPath: Value(null),
        thumbnailPath: Value(null),
        attachmentId: Value(null),
        size: Value(null),
        stage: Value(null),
        progress: Value(null),
      ),
    );
  }

  /// Lets the files of the outbox entry [idKey] of [kind] be worked on again
  /// from their last finished stage: the user sends a failed message once more.
  Future<int> retryOutboxOfEntry(ConversationKindEnum kind, String idKey) {
    return (update(outboxAttachmentsTable)..where((t) => _entryKeyOf(t, kind).equals(idKey))).write(
      const OutboxAttachmentDataCompanion(failure: Value(null), attempts: Value(0), interruptions: Value(0)),
    );
  }

  /// Makes [rows] the files of the outbox entry [idKey] of [kind], in their
  /// order, and answers the ids of the rows it no longer has: the user changed
  /// a message not sent yet. A row of [rows] already there keeps what the
  /// attachments outbox worker wrote to it but its position, the others are
  /// added, and every file of the entry is worked on again from its last
  /// finished stage, as [retryOutboxOfEntry] does. To be called inside the
  /// transaction that writes the entry, as [replaceOfMessage] is.
  Future<List<String>> replaceOutboxOfEntry(
    ConversationKindEnum kind,
    String idKey,
    List<OutboxAttachmentData> rows,
  ) async {
    final stored =
        await (selectOnly(outboxAttachmentsTable)
              ..addColumns([outboxAttachmentsTable.id])
              ..where(_entryKeyOf(outboxAttachmentsTable, kind).equals(idKey)))
            .map((row) => row.read(outboxAttachmentsTable.id)!)
            .get();
    final kept = {for (final row in rows) row.id};
    final removed = [
      for (final id in stored)
        if (!kept.contains(id)) id,
    ];
    await deleteOutboxRows(removed);
    await insertOutboxRows(rows);
    final storedIds = stored.toSet();
    for (final row in rows) {
      if (!storedIds.contains(row.id)) continue;
      await updateOutboxRow(row.id, OutboxAttachmentDataCompanion(position: Value(row.position)));
    }
    await retryOutboxOfEntry(kind, idKey);
    return removed;
  }

  /// The column that names the outbox entry of a file of [kind], one per
  /// kind of conversation as [_messageIdOf].
  static GeneratedColumn<String> _entryKeyOf($OutboxAttachmentsTableTable t, ConversationKindEnum kind) {
    return switch (kind) {
      ConversationKindEnum.chat => t.chatOutboxIdKey,
      ConversationKindEnum.sms => t.smsOutboxIdKey,
      ConversationKindEnum.groupMms => t.groupMmsOutboxIdKey,
    };
  }

  /// No stage runs on any row: said at start, when a stage that was running
  /// died with the app and begins again. A row left in [interruptedStage] is
  /// counted first: the app ended in that stage, and only the row is left to
  /// tell.
  Future<int> clearOutboxStages({required String interruptedStage}) {
    return transaction(() async {
      await (update(outboxAttachmentsTable)..where((t) => t.stage.equals(interruptedStage))).write(
        OutboxAttachmentDataCompanion.custom(interruptions: outboxAttachmentsTable.interruptions + const Constant(1)),
      );
      return (update(outboxAttachmentsTable)..where((t) => t.stage.isNotNull())).write(
        const OutboxAttachmentDataCompanion(stage: Value(null), progress: Value(null)),
      );
    });
  }

  /// Emits on every change of the files of messages not sent yet.
  Stream<void> watchOutboxChanges() {
    return attachedDatabase.tableUpdates(TableUpdateQuery.onTable(outboxAttachmentsTable)).map((_) {});
  }
}
