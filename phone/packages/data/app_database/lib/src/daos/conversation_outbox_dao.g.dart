// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'conversation_outbox_dao.dart';

// ignore_for_file: type=lint
mixin _$ConversationOutboxDaoMixin on DatabaseAccessor<AppDatabase> {
  $ConversationOutboxActionsTableTable get conversationOutboxActionsTable =>
      attachedDatabase.conversationOutboxActionsTable;
  ConversationOutboxDaoManager get managers =>
      ConversationOutboxDaoManager(this);
}

class ConversationOutboxDaoManager {
  final _$ConversationOutboxDaoMixin _db;
  ConversationOutboxDaoManager(this._db);
  $$ConversationOutboxActionsTableTableTableManager
  get conversationOutboxActionsTable =>
      $$ConversationOutboxActionsTableTableTableManager(
        _db.attachedDatabase,
        _db.conversationOutboxActionsTable,
      );
}
