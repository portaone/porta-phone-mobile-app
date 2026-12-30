import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/push_notification/push_notifications.dart';

/// The text of a message must not reach a log line or an error report, and both are built from the
/// `toString()` of what holds it.
void main() {
  const text = 'see you at five';
  final time = DateTime(2026);

  final chatMessage = ChatMessage(
    id: 1,
    idKey: 'k',
    senderId: 's',
    chatId: 2,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: text,
    createdAt: time,
    updatedAt: time,
    editedAt: null,
    deletedAt: null,
  );
  final smsMessage = SmsMessage(
    id: 1,
    idKey: 'k',
    externalId: null,
    conversationId: 2,
    fromPhoneNumber: '1',
    toPhoneNumber: '2',
    sendingStatus: SendingStatus.values.first,
    content: text,
    createdAt: time,
    updatedAt: time,
    deletedAt: null,
  );
  final groupMmsMessage = GroupMmsMessage(
    id: 1,
    idKey: 'k',
    externalId: null,
    conversationId: 2,
    fromPhoneNumber: '1',
    sendingStatus: SendingStatus.values.first,
    content: text,
    createdAt: time,
    updatedAt: time,
    deletedAt: null,
  );

  final holders = <Object>[
    chatMessage,
    ChatChannelMessageUpdate(chatMessage),
    smsMessage,
    SmsChannelMessageUpdate(smsMessage),
    groupMmsMessage,
    GroupMmsChannelMessageUpdate(groupMmsMessage),
    GroupMmsMessageUpdate(groupMmsMessage),
    const ChatOutboxMessageEntry(idKey: 'k', chatId: 2, content: text),
    const ChatOutboxMessageEditEntry(id: 1, idKey: 'k', chatId: 2, newContent: text),
    const SmsOutboxMessageEntry(idKey: 'k', fromPhoneNumber: '1', toPhoneNumber: '2', conversationId: 2, content: text),
    const GroupMmsOutboxMessageEntry(idKey: 'k', fromPhoneNumber: '1', toPhoneNumbers: ['2', '3'], content: text),
    SystemNotification(
      id: 1,
      title: text,
      content: text,
      type: SystemNotificationType.values.first,
      seen: false,
      createdAt: time,
      updatedAt: time,
    ),
    ActiveMessagePush(
      notificationId: 'n',
      kind: ConversationKind.chat,
      messageId: 1,
      conversationId: 2,
      title: text,
      body: text,
      time: time,
    ),
    UnknownPush('n', title: text, body: text),
    GroupMmsMessagePush('n', 1, 2, title: text, body: text),
    AppLocalPush(1, text, text),
  ];
  for (final holder in holders) {
    test('${holder.runtimeType} leaves the text out', () {
      expect('$holder', isNot(contains(text)));
    });
  }
}
