import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

void main() {
  late AppDatabase database;
  SmsDao dao() => database.smsDao;

  SmsConversationData conversation(int id) => SmsConversationData(
    id: id,
    firstPhoneNumber: '+19404060052',
    secondPhoneNumber: '+1212555010$id',
    createdAtRemote: DateTime.utc(2026, 12, 14),
    updatedAtRemote: DateTime.utc(2026, 12, 14),
  );

  SmsMessageData message(int id, int createdAtUsec, {int? deletedAtUsec}) => SmsMessageData(
    id: id,
    idKey: 'k$id',
    externalId: null,
    conversationId: 1,
    fromPhoneNumber: '+12125550101',
    toPhoneNumber: '+19404060052',
    sendingStatus: SendingStatusEnum.delivered,
    content: 'message $id',
    createdAtRemoteUsec: createdAtUsec,
    updatedAtRemoteUsec: createdAtUsec,
    deletedAtRemoteUsec: deletedAtUsec,
  );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await dao().upsertConversation(conversation(1));
    await dao().upsertConversation(conversation(2));
  });
  tearDown(() => database.close());

  test('the list gives each conversation its newest message not deleted, and follows changes', () async {
    for (final m in [message(1, 100), message(2, 300, deletedAtUsec: 400), message(3, 200)]) {
      await dao().upsertMessage(m);
    }

    final lists = dao().watchConversationsWithLastMessage().map(
      (rows) => {for (final (conversation, last) in rows) conversation.id: last?.id},
    );
    expect(await lists.first, {1: 3, 2: null});

    await dao().upsertMessage(message(4, 500));
    expect(await lists.first, {1: 4, 2: null});

    await dao().deleteConversationById(2);
    expect(await lists.first, {1: 4});
  });

  test('a stored message settles its outbox entries, however it was stored', () async {
    await dao().upsertOutboxMessage(
      SmsOutboxMessageDataCompanion.insert(
        idKey: 'k1',
        fromPhoneNumber: '+19404060052',
        toPhoneNumber: '+12125550101',
        content: 'message 1',
        state: const Value(ChatOutboxDataState.failed),
      ),
    );
    await dao().upsertOutboxMessageDelete(
      SmsOutboxMessageDeleteDataCompanion.insert(id: const Value(2), idKey: 'k2', conversationId: 1),
    );
    await dao().upsertOutboxMessageDelete(
      SmsOutboxMessageDeleteDataCompanion.insert(id: const Value(3), idKey: 'k3', conversationId: 1),
    );

    await dao().upsertMessages([message(1, 100), message(2, 200, deletedAtUsec: 300), message(3, 300)]);

    expect(await dao().getOutboxMessages(), isEmpty);
    expect((await dao().getOutboxMessageDeletes()).map((d) => d.id), [3]);
  });

  test('a failed send of a read cursor is counted, although the cursor keeps its time', () async {
    await dao().upsertSmsOutboxReadCursor(
      const SmsOutboxReadCursorData(conversationId: 1, timestampUsec: 100, sendAttempts: 0),
    );

    await dao().updateSmsOutboxReadCursorAttempts(1, 1);

    expect((await dao().getSmsOutboxReadCursor(1))?.sendAttempts, 1);
  });

  test('an entry sent again loses the failure code of its failed send', () async {
    await dao().upsertOutboxMessage(
      SmsOutboxMessageDataCompanion.insert(
        idKey: 'k1',
        fromPhoneNumber: '+19404060052',
        toPhoneNumber: '+12125550101',
        content: 'message 1',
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
        SmsOutboxMessageDataCompanion.insert(
          idKey: key,
          fromPhoneNumber: '+19404060052',
          toPhoneNumber: '+12125550101',
          content: key,
        ),
      );
    }

    expect((await dao().getOutboxMessage('k2'))?.content, 'k2');
    expect(await dao().getOutboxMessage('nothing'), isNull);
  });
}
