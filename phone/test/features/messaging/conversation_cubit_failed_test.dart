import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/features/chat_conversation/cubit/conversation_cubit.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockPhoenixSocket extends Mock implements PhoenixSocket {}

void main() {
  late AppDatabase db;
  late ChatsOutboxRepository outbox;
  late ConversationCubit cubit;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    outbox = ChatsOutboxRepository(appDatabase: db);
    final chats = ChatsRepository(appDatabase: db);
    final now = DateTime.now();
    await chats.upsertChat(
      Chat(id: 7, type: ChatType.direct, name: null, createdAt: now, updatedAt: now, members: const []),
    );
    cubit = ConversationCubit(
      (chatId: 7, participantId: null),
      _MockPhoenixSocket(),
      chats,
      outbox,
      ConversationOutboxRepository(appDatabase: db),
    );
  });

  tearDown(() async {
    await cubit.close();
    await db.close();
  });

  final failedMessage = const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: 7).incAttempt().toFailed();
  final failedEdit = const ChatOutboxMessageEditEntry(
    id: 501,
    idKey: 'sent-1',
    chatId: 7,
    newContent: 'new text',
  ).incAttempts().toFailed();
  final failedDelete = const ChatOutboxMessageDeleteEntry(id: 502, idKey: 'sent-2', chatId: 7).incAttempts().toFailed();

  test('Retry puts each failed entry back to pending with fresh attempts and the same key', () async {
    await outbox.upsertOutboxMessage(failedMessage);
    await outbox.upsertOutboxMessageEdit(failedEdit);
    await outbox.upsertOutboxMessageDelete(failedDelete);

    await cubit.retryFailed(ChatOutboxMessageFailure(failedMessage));
    await cubit.retryFailed(ChatOutboxEditFailure(failedEdit));
    await cubit.retryFailed(ChatOutboxDeleteFailure(failedDelete));

    final message = (await outbox.getChatOutboxMessages()).single;
    expect((message.idKey, message.isFailed, message.sendAttempts), ('k1', false, 0));
    final edit = (await outbox.getChatOutboxMessageEdits()).single;
    expect((edit.newContent, edit.isFailed, edit.sendAttempts), ('new text', false, 0));
    final delete = (await outbox.getChatOutboxMessageDeletes()).single;
    expect((delete.id, delete.isFailed, delete.sendAttempts), (502, false, 0));
  });

  test('Discard removes each failed entry from the outbox', () async {
    await outbox.upsertOutboxMessage(failedMessage);
    await outbox.upsertOutboxMessageEdit(failedEdit);
    await outbox.upsertOutboxMessageDelete(failedDelete);

    await cubit.discardFailed(ChatOutboxMessageFailure(failedMessage));
    await cubit.discardFailed(ChatOutboxEditFailure(failedEdit));
    await cubit.discardFailed(ChatOutboxDeleteFailure(failedDelete));

    expect(await outbox.getChatOutboxMessages(), isEmpty);
    expect(await outbox.getChatOutboxMessageEdits(), isEmpty);
    expect(await outbox.getChatOutboxMessageDeletes(), isEmpty);
  });
}
