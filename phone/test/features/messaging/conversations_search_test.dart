import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';

final _now = DateTime(2026, 11, 10, 12);

void main() {
  group('chats', () {
    final chats = <ChatConversationEntry>[
      (
        chat: Chat(id: 1, type: ChatType.group, name: 'Team', createdAt: _now, updatedAt: _now, members: const []),
        message: null,
      ),
      (
        chat: Chat(
          id: 2,
          type: ChatType.direct,
          name: null,
          createdAt: _now,
          updatedAt: _now,
          members: const [ChatMember(id: 1, chatId: 2, userId: 'peer', groupAuthorities: null)],
        ),
        message: ChatMessage(
          id: 2,
          idKey: 'k2',
          senderId: 'peer',
          chatId: 2,
          replyToId: null,
          forwardFromId: null,
          authorId: null,
          content: 'See you at Five',
          createdAt: _now,
          updatedAt: _now,
          editedAt: null,
          deletedAt: null,
        ),
      ),
    ];

    final contacts = [
      Contact(
        id: 7,
        sourceType: ContactSourceType.external,
        sourceId: 'peer',
        kind: ContactKind.visible,
        firstName: 'Yaroslav',
        lastName: 'Zhuk',
        isCurrentUser: false,
      ),
    ];

    List<int> found(String query) =>
        ChatConversationsState(conversations: chats)
            .conversationsMatching(ConversationsSearchState.none.withContacts(contacts).withQuery(query))
            .map((e) => e.chat.id)
            .toList();

    test('a name is found whatever the case of the query, as a watch keyboard capitalises it', () {
      expect(found('Ya'), [2]);
      expect(found('ya'), [2]);
      expect(found('TEAM'), [1]);
    });

    test('a name the contact lacks is not searched as the word null', () {
      expect(found('null'), isEmpty);
      expect(found('Yaroslav Zhuk'), [2]);
    });

    test('the last message is found whatever its case or the query\'s', () {
      expect(found('five'), [2]);
      expect(found('See'), [2]);
      expect(found('nothing'), isEmpty);
    });
  });

  group('SMS', () {
    final conversations = <(SmsConversation, SmsMessage?)>[
      (
        SmsConversation(id: 1, firstPhoneNumber: '+1202', secondPhoneNumber: '+1303', createdAt: _now, updatedAt: _now),
        SmsMessage(
          id: 1,
          idKey: 'k1',
          externalId: null,
          conversationId: 1,
          fromPhoneNumber: '+1303',
          toPhoneNumber: '+1202',
          sendingStatus: SmsSendingStatus.values.first,
          content: 'Your Code is 4821',
          createdAt: _now,
          updatedAt: _now,
          deletedAt: null,
        ),
      ),
    ];

    bool found(String query) {
      final (conversation, message) = conversations.single;
      final row = SmsListConversation(conversation, message);
      return ConversationsSearchState(query: query).findsByNumbers(row.phoneNumbers, row.lastText);
    }

    test('the last message is found whatever the case of the query', () {
      expect(found('Code'), isTrue);
      expect(found('code'), isTrue);
      expect(found('Your'), isTrue);
      expect(found('1303'), isTrue);
      expect(found('nothing'), isFalse);
    });

    test('a query is found in one number, not across the two', () {
      // The numbers are +1202 and +1303: "2+1" is the end of one and the start of the other.
      expect(found('2+1'), isFalse);
      expect(found(''), isTrue);
    });
  });
}
