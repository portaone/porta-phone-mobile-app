import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

void main() {
  late AppDatabase db;
  late ChatsRepository chats;
  late ChatsOutboxRepository outbox;

  final now = DateTime(2026, 11, 30, 12);

  ChatMessage message(int id, String idKey, {String content = 'text', DateTime? deletedAt}) => ChatMessage(
    id: id,
    idKey: idKey,
    senderId: 'me',
    chatId: 7,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: content,
    createdAt: now,
    updatedAt: now,
    editedAt: null,
    deletedAt: deletedAt,
  );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    chats = ChatsRepository(appDatabase: db);
    outbox = ChatsOutboxRepository(appDatabase: db);
    await chats.upsertChat(
      Chat(id: 7, type: ChatType.direct, name: null, createdAt: now, updatedAt: now, members: const []),
    );
    // The messages as the app had them before the user changed them.
    await chats.upsertMessages([for (var id = 1; id <= 4; id++) message(id, 'm$id')], silent: true);
  });

  tearDown(() => db.close());

  test('a page of messages, as the history fetch stores it silently, drops only what the server carried out', () async {
    await outbox.upsertOutboxMessage(
      const ChatOutboxMessageEntry(idKey: 'k-stored', content: 'hi', chatId: 7).toFailed(),
    );
    await outbox.upsertOutboxMessage(
      const ChatOutboxMessageEntry(idKey: 'k-not-stored', content: 'hi', chatId: 7).toFailed(),
    );
    await outbox.upsertOutboxMessageEdit(
      const ChatOutboxMessageEditEntry(id: 1, idKey: 'm1', chatId: 7, newContent: 'made').toFailed(),
    );
    await outbox.upsertOutboxMessageEdit(
      const ChatOutboxMessageEditEntry(id: 2, idKey: 'm2', chatId: 7, newContent: 'not made').toFailed(),
    );
    await outbox.upsertOutboxMessageDelete(
      const ChatOutboxMessageDeleteEntry(id: 3, idKey: 'm3', chatId: 7).toFailed(),
    );
    await outbox.upsertOutboxMessageDelete(
      const ChatOutboxMessageDeleteEntry(id: 4, idKey: 'm4', chatId: 7).toFailed(),
    );

    await outbox.dropSettledBy([
      message(10, 'k-stored', content: 'hi'),
      message(1, 'm1', content: 'made'),
      message(2, 'm2', content: 'as before'),
      message(3, 'm3', deletedAt: now),
      message(4, 'm4'),
    ]);

    expect((await outbox.getChatOutboxMessages()).map((e) => e.idKey), ['k-not-stored']);
    expect((await outbox.getChatOutboxMessageEdits()).map((e) => e.id), [2]);
    expect((await outbox.getChatOutboxMessageDeletes()).map((e) => e.id), [4]);
  });

  test('no messages drop nothing', () async {
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hi', chatId: 7).toFailed());

    await outbox.dropSettledBy(const []);

    expect(await outbox.getChatOutboxMessages(), hasLength(1));
  });

  test('a deleted message drops an edit of it, whatever its text', () async {
    await outbox.upsertOutboxMessageEdit(
      const ChatOutboxMessageEditEntry(id: 1, idKey: 'm1', chatId: 7, newContent: 'not made').toFailed(),
    );

    await outbox.dropSettledBy([message(1, 'm1', content: '-', deletedAt: now)]);

    expect(await outbox.getChatOutboxMessageEdits(), isEmpty);
  });
}
