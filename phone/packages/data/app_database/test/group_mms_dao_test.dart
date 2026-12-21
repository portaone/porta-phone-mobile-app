import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

void main() {
  late AppDatabase database;
  GroupMmsDao dao() => database.groupMmsDao;

  const us = '+19404060052';
  const them = '+12125550101';

  GroupMmsConversationData conversation(int id) => GroupMmsConversationData(
    id: id,
    phoneNumbers: '+12125550101,+13105550102,+19404060052',
    readOnly: false,
    createdAtRemote: DateTime.utc(2026, 12, 14),
    updatedAtRemote: DateTime.utc(2026, 12, 14),
  );

  GroupMmsMessageData message(int id, int createdAtUsec, {String from = them}) => GroupMmsMessageData(
    id: id,
    idKey: null,
    externalId: null,
    conversationId: 31,
    fromPhoneNumber: from,
    sendingStatus: SendingStatusEnum.delivered,
    recipients: const [],
    content: 'message $id',
    createdAtRemoteUsec: createdAtUsec,
    updatedAtRemoteUsec: createdAtUsec,
    deletedAtRemoteUsec: null,
  );

  Future<List<int>> storedIds() async {
    final messages = await dao().getMessageHistory(31, limit: 100);
    return messages.map((m) => m.id).toList()..sort();
  }

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await dao().upsertConversation(conversation(31));
  });
  tearDown(() => database.close());

  group('the clear mark', () {
    test('drops the history up to it, and a first store is not a delete', () async {
      await dao().upsertMessages([message(1, 100), message(2, 200), message(3, 300)]);

      final result = await dao().clearConversation(31, 200);

      expect(result, (changed: true, removed: 2));
      expect(await storedIds(), [3]);
    });

    test('a repeat of the mark changes nothing, a later one moves it, an earlier one is ignored', () async {
      await dao().clearConversation(31, 200);
      await dao().upsertMessages([message(3, 300), message(4, 400)]);

      expect(await dao().clearConversation(31, 200), (changed: false, removed: 0));
      expect(await dao().clearConversation(31, 300), (changed: true, removed: 1));
      expect(await dao().clearConversation(31, 100), (changed: false, removed: 0));
      expect(await storedIds(), [4]);
    });

    test('keeps cleared messages from being stored again', () async {
      await dao().clearConversation(31, 200);

      final stored = await dao().upsertMessages([message(1, 100), message(2, 200), message(3, 300)]);

      expect(stored.stored.map((m) => m.id), [3]);
      expect(await storedIds(), [3]);
    });
  });

  test('the list gives each conversation its newest message left, and follows changes', () async {
    await dao().upsertConversation(conversation(32));
    await dao().upsertMessages([message(1, 100), message(2, 300), message(3, 200)]);

    final lists = dao().watchConversationsWithLastMessage().map(
      (rows) => {for (final (conversation, last) in rows) conversation.id: last?.id},
    );
    expect(await lists.first, {31: 2, 32: null});

    await dao().clearConversation(31, 300);
    expect(await lists.first, {31: null, 32: null});

    await dao().upsertMessages([message(4, 400)]);
    expect(await lists.first, {31: 4, 32: null});
  });

  test('keeps the recipients of a message, replaced whole by a newer copy', () async {
    const delivered = GroupMmsRecipientRecord(phoneNumber: '+1', sendingStatus: SendingStatusEnum.delivered);
    const failed = GroupMmsRecipientRecord(
      phoneNumber: '+2',
      sendingStatus: SendingStatusEnum.failed,
      sendingFailure: DeliveryFailureReasonEnum.cannotReceive,
    );
    const sent = GroupMmsRecipientRecord(phoneNumber: '+2', sendingStatus: SendingStatusEnum.sent);

    await dao().upsertMessages([
      message(1, 100, from: us).copyWith(recipients: [delivered, sent]),
    ]);
    await dao().upsertMessages([
      message(1, 100, from: us).copyWith(recipients: [delivered, failed]),
    ]);

    expect((await dao().getMessageById(1))!.recipients, [delivered, failed]);
  });

  test('a message from any of the user numbers is not unread', () async {
    await database.smsDao.upsertUserSmsNumbers([const UserSmsNumberData(phoneNumber: us)]);
    await dao().upsertMessages([message(1, 100), message(2, 200, from: us), message(3, 300)]);

    expect(await dao().unreadCountPerConversation({31: 100}), {31: 1});
    expect(await dao().unreadCountPerConversation({}), {31: 2});
  });

  test('a stored message settles the outbox entry it was sent as', () async {
    await dao().upsertOutboxMessage(
      const GroupMmsOutboxMessageData(
        idKey: 'k1',
        conversationId: 31,
        fromPhoneNumber: us,
        toPhoneNumbers: '+12125550101,+13105550102',
        content: 'hello',
        sendAttempts: 0,
        state: ChatOutboxDataState.failed,
        failureCode: null,
      ),
    );

    await dao().upsertMessages([message(5, 500, from: us).copyWith(idKey: const Value('k1'))]);

    expect(await dao().getOutboxMessages(), isEmpty);
  });

  test('recording a send of an entry that is gone brings nothing back', () async {
    final updated = await dao().updateOutboxMessageSending('gone', 1, ChatOutboxDataState.pending);

    expect(updated, 0);
    expect(await dao().getOutboxMessages(), isEmpty);
  });

  test('the mute is written once and reported as a change only when it changes', () async {
    expect(await dao().upsertConversationNotificationMute(31, muted: true), isTrue);
    expect(await dao().upsertConversationNotificationMute(31, muted: true), isFalse);
    expect(await dao().upsertConversationNotificationMute(31, muted: true, mutedUntilUsec: 5), isTrue);
    expect((await dao().getConversationUserSettings(31))?.mutedUntilUsec, 5);
  });

  test('an entry sent again loses the failure code of its failed send', () async {
    await dao().upsertOutboxMessage(
      GroupMmsOutboxMessageDataCompanion.insert(
        idKey: 'k1',
        fromPhoneNumber: us,
        toPhoneNumbers: '["+1","+2"]',
        content: 'hi',
        state: const Value(ChatOutboxDataState.failed),
        failureCode: const Value('group_mms_toll_free'),
      ),
    );
    final failed = (await dao().getOutboxMessages()).single;

    await dao().upsertOutboxMessage(
      failed.copyWith(state: ChatOutboxDataState.pending, failureCode: const Value(null)),
    );

    final retried = (await dao().getOutboxMessages()).single;
    expect(retried.state, ChatOutboxDataState.pending);
    expect(retried.failureCode, isNull);
  });

  test('an outbox entry is read alone by its key, and is none once it is gone', () async {
    for (final key in ['k1', 'k2']) {
      await dao().upsertOutboxMessage(
        GroupMmsOutboxMessageDataCompanion.insert(
          idKey: key,
          fromPhoneNumber: us,
          toPhoneNumbers: '["+1","+2"]',
          content: key,
        ),
      );
    }

    expect((await dao().getOutboxMessage('k2'))?.content, 'k2');
    expect(await dao().getOutboxMessage('nothing'), isNull);
  });
}
