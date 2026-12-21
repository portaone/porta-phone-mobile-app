import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

void main() {
  late AppDatabase database;
  ChatsDao dao() => database.chatsDao;

  ChatData chat(int id) => ChatData(
    id: id,
    type: ChatTypeEnum.direct,
    name: null,
    createdAtRemote: DateTime.utc(2026, 12, 14),
    updatedAtRemote: DateTime.utc(2026, 12, 14),
  );

  ChatMessageData message(int id, int createdAtUsec, {int? deletedAtUsec}) => ChatMessageData(
    id: id,
    idKey: 'k$id',
    senderId: 'peer',
    chatId: 1,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: 'message $id',
    createdAtRemoteUsec: createdAtUsec,
    updatedAtRemoteUsec: createdAtUsec,
    editedAtRemoteUsec: null,
    deletedAtRemoteUsec: deletedAtUsec,
  );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await dao().upsertChat(chat(1));
    await dao().upsertChat(chat(2));
    await dao().upsertChatMember(const ChatMemberData(id: 1, chatId: 1, userId: 'me'));
    await dao().upsertChatMember(const ChatMemberData(id: 2, chatId: 1, userId: 'peer'));
  });
  tearDown(() => database.close());

  test('the list gives each chat its members and newest message not deleted, and follows changes', () async {
    for (final m in [message(1, 100), message(2, 300, deletedAtUsec: 400), message(3, 200)]) {
      await dao().upsertChatMessage(m);
    }

    final lists = dao().watchChatsWithMembersAndLastMessage().map(
      (rows) => {
        for (final (chat, last) in rows) chat.chatData.id: '${last?.id} ${chat.members.map((m) => m.userId).join(',')}',
      },
    );
    expect(await lists.first, {1: '3 me,peer', 2: 'null '});

    await dao().upsertChatMessage(message(4, 500));
    expect((await lists.first)[1], '4 me,peer');

    await dao().deleteChatById(2);
    expect((await lists.first).keys, [1]);
  });

  test('a failed send of a read cursor is counted, although the cursor keeps its time', () async {
    await dao().upsertChatOutboxReadCursor(
      const ChatOutboxReadCursorData(chatId: 1, timestampUsec: 100, sendAttempts: 0),
    );

    await dao().updateChatOutboxReadCursorAttempts(1, 1);

    expect((await dao().getChatOutboxReadCursor(1))?.sendAttempts, 1);
  });

  test('an entry sent again loses the failure code of its failed send', () async {
    await dao().upsertChatOutboxMessage(
      ChatOutboxMessageDataCompanion.insert(
        idKey: 'k1',
        chatId: const Value(1),
        content: 'message 1',
        state: const Value(ChatOutboxDataState.failed),
        failureCode: const Value('forbidden'),
      ),
    );
    final failed = (await dao().getChatOutboxMessages()).single;

    await dao().upsertChatOutboxMessage(
      failed.copyWith(state: ChatOutboxDataState.pending, failureCode: const Value(null)),
    );

    final retried = (await dao().getChatOutboxMessages()).single;
    expect(retried.state, ChatOutboxDataState.pending);
    expect(retried.failureCode, isNull);
  });
}
