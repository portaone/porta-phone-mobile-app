// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'group_mms_dao.dart';

// ignore_for_file: type=lint
mixin _$GroupMmsDaoMixin on DatabaseAccessor<AppDatabase> {
  $GroupMmsConversationsTableTable get groupMmsConversationsTable =>
      attachedDatabase.groupMmsConversationsTable;
  $GroupMmsConversationUserSettingsTableTable
  get groupMmsConversationUserSettingsTable =>
      attachedDatabase.groupMmsConversationUserSettingsTable;
  $GroupMmsMessagesTableTable get groupMmsMessagesTable =>
      attachedDatabase.groupMmsMessagesTable;
  $GroupMmsMessageSyncCursorTableTable get groupMmsMessageSyncCursorTable =>
      attachedDatabase.groupMmsMessageSyncCursorTable;
  $GroupMmsMessageReadCursorTableTable get groupMmsMessageReadCursorTable =>
      attachedDatabase.groupMmsMessageReadCursorTable;
  $GroupMmsOutboxMessagesTableTable get groupMmsOutboxMessagesTable =>
      attachedDatabase.groupMmsOutboxMessagesTable;
  $GroupMmsOutboxReadCursorsTableTable get groupMmsOutboxReadCursorsTable =>
      attachedDatabase.groupMmsOutboxReadCursorsTable;
  $UserSmsNumbersTableTable get userSmsNumbersTable =>
      attachedDatabase.userSmsNumbersTable;
  GroupMmsDaoManager get managers => GroupMmsDaoManager(this);
}

class GroupMmsDaoManager {
  final _$GroupMmsDaoMixin _db;
  GroupMmsDaoManager(this._db);
  $$GroupMmsConversationsTableTableTableManager
  get groupMmsConversationsTable =>
      $$GroupMmsConversationsTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsConversationsTable,
      );
  $$GroupMmsConversationUserSettingsTableTableTableManager
  get groupMmsConversationUserSettingsTable =>
      $$GroupMmsConversationUserSettingsTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsConversationUserSettingsTable,
      );
  $$GroupMmsMessagesTableTableTableManager get groupMmsMessagesTable =>
      $$GroupMmsMessagesTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsMessagesTable,
      );
  $$GroupMmsMessageSyncCursorTableTableTableManager
  get groupMmsMessageSyncCursorTable =>
      $$GroupMmsMessageSyncCursorTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsMessageSyncCursorTable,
      );
  $$GroupMmsMessageReadCursorTableTableTableManager
  get groupMmsMessageReadCursorTable =>
      $$GroupMmsMessageReadCursorTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsMessageReadCursorTable,
      );
  $$GroupMmsOutboxMessagesTableTableTableManager
  get groupMmsOutboxMessagesTable =>
      $$GroupMmsOutboxMessagesTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsOutboxMessagesTable,
      );
  $$GroupMmsOutboxReadCursorsTableTableTableManager
  get groupMmsOutboxReadCursorsTable =>
      $$GroupMmsOutboxReadCursorsTableTableTableManager(
        _db.attachedDatabase,
        _db.groupMmsOutboxReadCursorsTable,
      );
  $$UserSmsNumbersTableTableTableManager get userSmsNumbersTable =>
      $$UserSmsNumbersTableTableTableManager(
        _db.attachedDatabase,
        _db.userSmsNumbersTable,
      );
}
