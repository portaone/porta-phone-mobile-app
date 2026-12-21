import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockChatsRepository extends Mock implements ChatsRepository {}

class _MockChatsOutboxRepository extends Mock implements ChatsOutboxRepository {}

class _MockConversationOutboxRepository extends Mock implements ConversationOutboxRepository {}

final _at = DateTime(2026, 12, 14, 12);

final _chat = Chat(
  id: 1,
  type: ChatType.direct,
  name: null,
  createdAt: _at,
  updatedAt: _at,
  members: const [ChatMember(id: 1, chatId: 1, userId: 'peer', groupAuthorities: null)],
);

void main() {
  test('the list is the stored chats, and a member is found by the contact the search has', () async {
    final chats = StreamController<List<(Chat, ChatMessage?)>>();
    final chatsRepository = _MockChatsRepository();
    final outboxRepository = _MockChatsOutboxRepository();
    when(() => chatsRepository.watchChatsWithLastMessages()).thenAnswer((_) => chats.stream);
    when(() => outboxRepository.watchChatOutboxMessages()).thenAnswer((_) => Stream.value(const []));
    final conversationOutbox = _MockConversationOutboxRepository();
    when(() => conversationOutbox.watchActions()).thenAnswer((_) => Stream.value(const []));
    final cubit = ChatConversationsCubit(chatsRepository, outboxRepository, conversationOutbox);

    expect(cubit.state.initialising, isTrue);
    chats.add([(_chat, null)]);
    await pumpEventQueue();

    expect(cubit.state.initialising, isFalse);
    final search = ConversationsSearchState(query: 'yaro', contactTextByUser: const {'peer': 'yaroslav zhuk'});
    expect(cubit.state.conversationsMatching(search), hasLength(1));
    expect(cubit.state.conversationsMatching(ConversationsSearchState(query: 'nobody')), isEmpty);
    await cubit.close();
  });

  test('a first message to someone with no chat is a draft until a direct chat with them is stored', () {
    const draft = ChatOutboxMessageEntry(idKey: 'k1', content: 'hi', participantId: 'peer');
    const toOther = ChatOutboxMessageEntry(idKey: 'k2', content: 'hello there', participantId: 'other');
    final state = ChatConversationsState(outbox: const [draft, toOther]);

    expect(state.draftsMatching(ConversationsSearchState.none), const [ChatListDraft(draft), ChatListDraft(toOther)]);
    expect(
      state.copyWith(conversations: [(chat: _chat, message: null)]).draftsMatching(ConversationsSearchState.none),
      const [ChatListDraft(toOther)],
    );
    expect(state.draftsMatching(ConversationsSearchState(query: 'THERE')), const [ChatListDraft(toOther)]);
  });
}
