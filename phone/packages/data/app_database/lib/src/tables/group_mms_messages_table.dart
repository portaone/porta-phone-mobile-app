import 'dart:convert';

import 'package:app_database/src/tables/group_mms_conversations_table.dart';
import 'package:app_database/src/tables/sending_enums.dart';
import 'package:drift/drift.dart';

/// A recipient of the user's own group message, with its delivery status.
class GroupMmsRecipientRecord {
  const GroupMmsRecipientRecord({required this.phoneNumber, required this.sendingStatus, this.sendingFailure});

  final String phoneNumber;
  final SendingStatusEnum sendingStatus;
  final DeliveryFailureReasonEnum? sendingFailure;

  @override
  bool operator ==(Object other) =>
      other is GroupMmsRecipientRecord &&
      other.phoneNumber == phoneNumber &&
      other.sendingStatus == sendingStatus &&
      other.sendingFailure == sendingFailure;

  @override
  int get hashCode => Object.hash(phoneNumber, sendingStatus, sendingFailure);
}

/// The recipients as JSON text: read only with their message, never queried,
/// and always replaced whole, so a table of their own would buy nothing.
class GroupMmsRecipientsConverter extends TypeConverter<List<GroupMmsRecipientRecord>, String> {
  const GroupMmsRecipientsConverter();

  @override
  List<GroupMmsRecipientRecord> fromSql(String fromDb) {
    return [
      for (final item in (jsonDecode(fromDb) as List).cast<Map<String, dynamic>>())
        GroupMmsRecipientRecord(
          phoneNumber: item['phone_number'] as String,
          // A value written by a newer app is read as the safest one, not a crash.
          sendingStatus: SendingStatusEnum.values.asNameMap()[item['sending_status']] ?? SendingStatusEnum.sent,
          sendingFailure: DeliveryFailureReasonEnum.values.asNameMap()[item['sending_failure']],
        ),
    ];
  }

  @override
  String toSql(List<GroupMmsRecipientRecord> value) {
    return jsonEncode([
      for (final r in value)
        {
          'phone_number': r.phoneNumber,
          'sending_status': r.sendingStatus.name,
          'sending_failure': r.sendingFailure?.name,
        },
    ]);
  }
}

/// A message of a group MMS conversation. Its recipients are the
/// conversation's numbers but [fromPhoneNumber]; [recipients] holds their
/// statuses for the user's own messages.
@TableIndex(name: 'group_mms_messages_conversation_created', columns: {#conversationId, #createdAtRemoteUsec})
@DataClassName('GroupMmsMessageData')
class GroupMmsMessagesTable extends Table {
  @override
  String get tableName => 'group_mms_messages';

  @override
  Set<Column> get primaryKey => {id};

  IntColumn get id => integer()();

  TextColumn get idKey => text().nullable()();

  TextColumn get externalId => text().nullable()();

  IntColumn get conversationId => integer().references(GroupMmsConversationsTable, #id, onDelete: KeyAction.cascade)();

  TextColumn get fromPhoneNumber => text()();

  /// The whole message's status, as for SMS: the core computes it from the recipients'.
  TextColumn get sendingStatus => textEnum<SendingStatusEnum>()();

  /// Each recipient of the user's own message with its status; empty for a
  /// received message.
  TextColumn get recipients => text().map(const GroupMmsRecipientsConverter()).withDefault(const Constant('[]'))();

  TextColumn get content => text()();

  IntColumn get createdAtRemoteUsec => integer()();

  IntColumn get updatedAtRemoteUsec => integer()();

  IntColumn get deletedAtRemoteUsec => integer().nullable()();
}
