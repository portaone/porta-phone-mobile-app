import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

void main() {
  late AppDatabase database;
  ConversationOutboxDao dao() => database.conversationOutboxDao;

  ConversationOutboxActionData action(ConversationKindEnum kind, int id, ConversationOutboxActionEnum what) =>
      ConversationOutboxActionData(kind: kind, conversationId: id, action: what, sendAttempts: 0);

  setUp(() => database = AppDatabase(NativeDatabase.memory()));
  tearDown(() => database.close());

  test('one action per conversation of a kind; the same id of another kind is another conversation', () async {
    await dao().upsertAction(action(ConversationKindEnum.chat, 7, ConversationOutboxActionEnum.leave));
    await dao().upsertAction(action(ConversationKindEnum.chat, 7, ConversationOutboxActionEnum.delete));
    await dao().upsertAction(action(ConversationKindEnum.sms, 7, ConversationOutboxActionEnum.delete));

    final actions = await dao().getActions();
    expect(actions.map((a) => '${a.kind.name}:${a.conversationId}:${a.action.name}'), {
      'chat:7:delete',
      'sms:7:delete',
    });
  });

  test('attempts are written only to an action still queued, and a kind is wiped alone', () async {
    await dao().upsertAction(action(ConversationKindEnum.chat, 7, ConversationOutboxActionEnum.delete));
    await dao().upsertAction(action(ConversationKindEnum.groupMms, 3, ConversationOutboxActionEnum.clear));

    expect(await dao().updateActionAttempts(ConversationKindEnum.chat, 7, 2), 1);
    await dao().deleteAction(ConversationKindEnum.chat, 7);
    expect(await dao().updateActionAttempts(ConversationKindEnum.chat, 7, 3), 0);

    await dao().deleteActionsOfKind(ConversationKindEnum.groupMms);
    expect(await dao().getActions(), isEmpty);
  });
}
