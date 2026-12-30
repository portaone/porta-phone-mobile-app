import 'package:drift/drift.dart';

import 'chat_outbox_message_table.dart';
import 'group_mms_outbox_messages_table.dart';
import 'sms_outbox_messages_table.dart';

/// The files of messages not sent yet: a row per file of an entry of the
/// chat, SMS or group outbox. Exactly one of the three entry keys is set, and
/// the row goes with its entry.
///
/// The table is the queue of the attachments outbox worker and all it knows: a row with no
/// prepared file waits to be prepared, one with no attachment id waits to be
/// uploaded, one with a failure has failed for good. `stage` and `progress`
/// say what is being done to a row right now, for the screen to show.
///
/// Paths are relative to the outbox folder (`outbox/` under the application
/// support directory), as `<id>/<name>`: the absolute path of an app's folder
/// changes between launches on iOS.
@TableIndex(name: 'outbox_attachments_chat_outbox', columns: {#chatOutboxIdKey})
@TableIndex(name: 'outbox_attachments_sms_outbox', columns: {#smsOutboxIdKey})
@TableIndex(name: 'outbox_attachments_group_mms_outbox', columns: {#groupMmsOutboxIdKey})
@DataClassName('OutboxAttachmentData')
class OutboxAttachmentsTable extends Table {
  @override
  String get tableName => 'outbox_attachments';

  @override
  Set<Column> get primaryKey => {id};

  /// Made when the file is picked; also the name of the row's folder.
  TextColumn get id => text()();

  TextColumn get chatOutboxIdKey =>
      text().nullable().references(ChatOutboxMessageTable, #idKey, onDelete: KeyAction.cascade)();

  TextColumn get smsOutboxIdKey =>
      text().nullable().references(SmsOutboxMessagesTable, #idKey, onDelete: KeyAction.cascade)();

  TextColumn get groupMmsOutboxIdKey =>
      text().nullable().references(GroupMmsOutboxMessagesTable, #idKey, onDelete: KeyAction.cascade)();

  IntColumn get position => integer()();

  TextColumn get kind => text()();

  TextColumn get fileName => text().nullable()();

  /// The app's own copy of what was picked; null for a forwarded attachment,
  /// which has no file here.
  TextColumn get sourcePath => text().nullable()();

  /// The file to upload, once made; the source itself for what is not converted.
  TextColumn get preparedPath => text().nullable()();

  TextColumn get thumbnailPath => text().nullable()();

  /// Of the prepared file.
  TextColumn get contentType => text().nullable()();

  IntColumn get size => integer().nullable()();

  IntColumn get width => integer().nullable()();

  IntColumn get height => integer().nullable()();

  IntColumn get durationMs => integer().nullable()();

  TextColumn get preview => text().nullable()();

  TextColumn get waveform => text().nullable()();

  /// The thumbnail's own size, which the core asks for with it.
  IntColumn get thumbnailWidth => integer().nullable()();

  IntColumn get thumbnailHeight => integer().nullable()();

  /// The core's id once uploaded.
  TextColumn get attachmentId => text().nullable()();

  /// Why the file failed for good; null while it has not.
  TextColumn get failure => text().nullable()();

  /// `preparing` or `uploading` while a stage runs on the row.
  TextColumn get stage => text().nullable()();

  /// The share of the running stage done, 0 to 1.
  RealColumn get progress => real().nullable()();

  /// Stages that failed for a passing reason.
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// Conversions of the file that the app ended in: the process crashed in a
  /// converter, or was closed or killed meanwhile. Counted apart from
  /// [attempts], at the next start, since nothing in a process that ended
  /// can count it.
  IntColumn get interruptions => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime()();
}
