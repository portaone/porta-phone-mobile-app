// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attachments_dao.dart';

// ignore_for_file: type=lint
mixin _$AttachmentsDaoMixin on DatabaseAccessor<AppDatabase> {
  $ChatsTableTable get chatsTable => attachedDatabase.chatsTable;
  $ChatMessagesTableTable get chatMessagesTable =>
      attachedDatabase.chatMessagesTable;
  $SmsConversationsTableTable get smsConversationsTable =>
      attachedDatabase.smsConversationsTable;
  $SmsMessagesTableTable get smsMessagesTable =>
      attachedDatabase.smsMessagesTable;
  $GroupMmsConversationsTableTable get groupMmsConversationsTable =>
      attachedDatabase.groupMmsConversationsTable;
  $GroupMmsMessagesTableTable get groupMmsMessagesTable =>
      attachedDatabase.groupMmsMessagesTable;
  $MessageAttachmentsTableTable get messageAttachmentsTable =>
      attachedDatabase.messageAttachmentsTable;
  $ChatOutboxMessageTableTable get chatOutboxMessageTable =>
      attachedDatabase.chatOutboxMessageTable;
  $SmsOutboxMessagesTableTable get smsOutboxMessagesTable =>
      attachedDatabase.smsOutboxMessagesTable;
  $GroupMmsOutboxMessagesTableTable get groupMmsOutboxMessagesTable =>
      attachedDatabase.groupMmsOutboxMessagesTable;
  $OutboxAttachmentsTableTable get outboxAttachmentsTable =>
      attachedDatabase.outboxAttachmentsTable;
  AttachmentsDaoManager get managers => AttachmentsDaoManager(this);
}

class AttachmentsDaoManager {
  final _$AttachmentsDaoMixin _db;
  AttachmentsDaoManager(this._db);
  $$ChatsTableTableTableManager get chatsTable =>
      $$ChatsTableTableTableManager(_db.attachedDatabase, _db.chatsTable);
  $$ChatMessagesTableTableTableManager get chatMessagesTable =>
      $$ChatMessagesTableTableTableManager(
        _db.attachedDatabase,
        _db.chatMessagesTable,
      );
  $$SmsConversationsTableTableTableManager get smsConversationsTable =>
      $$SmsConversationsTableTableTableManager(
        _db.attachedDatabase,
        _db.smsConversationsTable,
      );
  $$SmsMessagesTableTableTableManager get smsMessagesTable =>
      $$SmsMessagesTableTableTableManager(
        _db.attachedDatabase,
        _db.smsMessagesTable,
      );
  $$GroupMmsConversationsTableTableTableManager
  get groupMmsConversationsTable =>
      $$GroupMmsConversationsTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsConversationsTable,
      );
  $$GroupMmsMessagesTableTableTableManager get groupMmsMessagesTable =>
      $$GroupMmsMessagesTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsMessagesTable,
      );
  $$MessageAttachmentsTableTableTableManager get messageAttachmentsTable =>
      $$MessageAttachmentsTableTableTableManager(
        _db.attachedDatabase,
        _db.messageAttachmentsTable,
      );
  $$ChatOutboxMessageTableTableTableManager get chatOutboxMessageTable =>
      $$ChatOutboxMessageTableTableTableManager(
        _db.attachedDatabase,
        _db.chatOutboxMessageTable,
      );
  $$SmsOutboxMessagesTableTableTableManager get smsOutboxMessagesTable =>
      $$SmsOutboxMessagesTableTableTableManager(
        _db.attachedDatabase,
        _db.smsOutboxMessagesTable,
      );
  $$GroupMmsOutboxMessagesTableTableTableManager
  get groupMmsOutboxMessagesTable =>
      $$GroupMmsOutboxMessagesTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsOutboxMessagesTable,
      );
  $$OutboxAttachmentsTableTableTableManager get outboxAttachmentsTable =>
      $$OutboxAttachmentsTableTableTableManager(
        _db.attachedDatabase,
        _db.outboxAttachmentsTable,
      );
}
