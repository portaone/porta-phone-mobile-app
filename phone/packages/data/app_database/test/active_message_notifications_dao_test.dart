import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

void main() {
  late AppDatabase database;

  setUp(() => database = AppDatabase(NativeDatabase.memory()));
  tearDown(() => database.close());

  ActiveMessageNotificationsDao dao() => database.activeMessageNotificationsDao;

  ActiveMessageNotificationData notification(String id, ConversationKindEnum kind) => ActiveMessageNotificationData(
    notificationId: id,
    kind: kind,
    messageId: 1,
    conversationId: 7,
    title: 'Anna',
    body: 'hello',
    time: DateTime.utc(2026, 12, 1),
  );

  test('a chat and an SMS conversation with the same ids keep their notifications apart', () async {
    await dao().set(notification('chat', ConversationKindEnum.chat));
    await dao().set(notification('sms', ConversationKindEnum.sms));

    expect((await dao().getAllByConversation(ConversationKindEnum.sms, 7)).map((n) => n.notificationId), ['sms']);

    await dao().deleteByMessage(ConversationKindEnum.sms, 1);
    expect((await dao().getAllByConversation(ConversationKindEnum.chat, 7)).map((n) => n.notificationId), ['chat']);

    await dao().set(notification('sms', ConversationKindEnum.sms));
    await dao().deleteByConversation(ConversationKindEnum.chat, 7);
    expect((await dao().getAllByConversation(ConversationKindEnum.sms, 7)).map((n) => n.notificationId), ['sms']);
  });
}
