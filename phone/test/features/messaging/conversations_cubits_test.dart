import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockPhoenixSocket extends Mock implements PhoenixSocket {}

class _MockSmsRepository extends Mock implements SmsRepository {}

class _MockChatsRepository extends Mock implements ChatsRepository {}

class _MockContactsRepository extends Mock implements ContactsRepository {}

const _wait = Duration(seconds: 5);

DateTime _at(int hour) => DateTime.utc(2026, 12, 1, hour);

SmsConversation _sms(int id) => SmsConversation(
  id: id,
  firstPhoneNumber: '+1202',
  secondPhoneNumber: '+1$id',
  createdAt: _at(1),
  updatedAt: _at(1),
);

SmsMessage _smsMessage(int conversationId, int hour) => SmsMessage(
  id: conversationId * 100 + hour,
  idKey: 'k$conversationId-$hour',
  externalId: null,
  conversationId: conversationId,
  fromPhoneNumber: '+1$conversationId',
  toPhoneNumber: '+1202',
  sendingStatus: SmsSendingStatus.sent,
  content: 'hi',
  createdAt: _at(hour),
  updatedAt: _at(hour),
  deletedAt: null,
);

Chat _chat(int id) => Chat(
  id: id,
  type: ChatType.direct,
  name: null,
  createdAt: _at(1),
  updatedAt: _at(1),
  members: [ChatMember(id: id, chatId: id, userId: 'peer-$id', groupAuthorities: null)],
);

ChatMessage _chatMessage(int chatId, int hour) => ChatMessage(
  id: chatId * 100 + hour,
  idKey: 'k$chatId-$hour',
  senderId: 'peer-$chatId',
  chatId: chatId,
  replyToId: null,
  forwardFromId: null,
  authorId: null,
  content: 'hi',
  createdAt: _at(hour),
  updatedAt: _at(hour),
  editedAt: null,
  deletedAt: null,
);

void main() {
  setUpAll(() => registerFallbackValue(ContactSourceType.external));

  group('the SMS list', () {
    late StreamController<SmsEvent> events;
    late SmsConversationsCubit cubit;

    setUp(() async {
      final repository = _MockSmsRepository();
      events = StreamController<SmsEvent>();
      when(() => repository.eventBus).thenAnswer((_) => events.stream);
      when(() => repository.getConversationsWithLastMessages())
          .thenAnswer((_) async => [(_sms(1), _smsMessage(1, 10)), (_sms(2), _smsMessage(2, 9))]);
      cubit = SmsConversationsCubit(_MockPhoenixSocket(), repository)..init();
      await cubit.stream.firstWhere((state) => state.conversations.isNotEmpty);
    });

    tearDown(() async {
      await cubit.close();
      await events.close();
    });

    test('a new message brings its conversation to the top, whatever came for a conversation not listed', () async {
      events
        ..add(SmsMessageUpdate(_smsMessage(99, 12)))
        ..add(SmsMessageUpdate(_smsMessage(2, 11)));

      final state = await cubit.stream.firstWhere((s) => s.conversations.first.$1.id == 2).timeout(_wait);

      expect(state.conversations.map((e) => e.$1.id), [2, 1]);
    });
  });

  group('the chat list', () {
    late StreamController<ChatsEvent> events;
    late ChatConversationsCubit cubit;

    setUp(() async {
      final repository = _MockChatsRepository();
      final contacts = _MockContactsRepository();
      events = StreamController<ChatsEvent>();
      when(() => repository.eventBus).thenAnswer((_) => events.stream);
      when(() => repository.getChatsWithLastMessages())
          .thenAnswer((_) async => [(_chat(1), _chatMessage(1, 10)), (_chat(2), _chatMessage(2, 9))]);
      when(() => contacts.getContactBySource(any(), any())).thenAnswer((_) async => null);
      cubit = ChatConversationsCubit(_MockPhoenixSocket(), repository, contacts)..init();
      await cubit.stream.firstWhere((state) => state.conversations.isNotEmpty);
    });

    tearDown(() async {
      await cubit.close();
      await events.close();
    });

    test('a message of a chat not listed changes nothing and the list goes on', () async {
      events
        ..add(ChatMessageUpdate(_chatMessage(99, 12)))
        ..add(ChatMessageUpdate(_chatMessage(2, 11)));

      final state = await cubit.stream.firstWhere((s) => s.conversations.first.chat.id == 2).timeout(_wait);

      expect(state.conversations.map((e) => e.chat.id), [2, 1]);
    });
  });
}
