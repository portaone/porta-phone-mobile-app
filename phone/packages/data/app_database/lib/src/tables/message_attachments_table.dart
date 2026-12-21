import 'package:drift/drift.dart';

import 'chat_messages_table.dart';
import 'group_mms_messages_table.dart';
import 'sms_messages_table.dart';

/// The files of stored messages, as the core sent them: a row per attachment
/// of a chat, SMS or group message. Exactly one of the three message keys is
/// set, and the row goes with its message.
///
/// `kind` and `status` are kept as the core's own text, not as an enum of the
/// database: a value this build does not know has to survive being stored, and
/// is given a meaning only when it is read.
///
/// The attachments of a page of messages are read by their message keys, hence
/// an index on each.
@TableIndex(name: 'message_attachments_chat_message', columns: {#chatMessageId})
@TableIndex(name: 'message_attachments_sms_message', columns: {#smsMessageId})
@TableIndex(name: 'message_attachments_group_mms_message', columns: {#groupMmsMessageId})
@DataClassName('MessageAttachmentData')
class MessageAttachmentsTable extends Table {
  @override
  String get tableName => 'message_attachments';

  @override
  Set<Column> get primaryKey => {id};

  /// The core's id of the attachment.
  TextColumn get id => text()();

  IntColumn get chatMessageId => integer().nullable().references(ChatMessagesTable, #id, onDelete: KeyAction.cascade)();

  IntColumn get smsMessageId => integer().nullable().references(SmsMessagesTable, #id, onDelete: KeyAction.cascade)();

  IntColumn get groupMmsMessageId =>
      integer().nullable().references(GroupMmsMessagesTable, #id, onDelete: KeyAction.cascade)();

  IntColumn get position => integer()();

  TextColumn get kind => text()();

  TextColumn get status => text()();

  TextColumn get fileName => text().nullable()();

  TextColumn get contentType => text().nullable()();

  IntColumn get size => integer().nullable()();

  IntColumn get width => integer().nullable()();

  IntColumn get height => integer().nullable()();

  IntColumn get durationMs => integer().nullable()();

  /// A thumbhash of the picture.
  TextColumn get preview => text().nullable()();

  /// Of a voice message: 64 values, base64.
  TextColumn get waveform => text().nullable()();

  TextColumn get thumbnailContentType => text().nullable()();

  IntColumn get thumbnailWidth => integer().nullable()();

  IntColumn get thumbnailHeight => integer().nullable()();
}
