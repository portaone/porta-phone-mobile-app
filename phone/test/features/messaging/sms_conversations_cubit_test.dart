import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockSmsRepository extends Mock implements SmsRepository {}

class _MockGroupMmsRepository extends Mock implements GroupMmsRepository {}

class _MockSmsOutboxRepository extends Mock implements SmsOutboxRepository {}

class _MockGroupMmsOutboxRepository extends Mock implements GroupMmsOutboxRepository {}

class _MockConversationOutboxRepository extends Mock implements ConversationOutboxRepository {}

final _at = DateTime(2026, 12, 14, 12);

final _conversation = SmsConversation(
  id: 1,
  firstPhoneNumber: '+1202',
  secondPhoneNumber: '+1303',
  createdAt: _at,
  updatedAt: _at,
);

final _group = GroupMmsConversation(
  id: 2,
  phoneNumbers: const ['+1202', '+1404'],
  readOnly: false,
  createdAt: _at,
  updatedAt: _at,
);

final _groupMessage = GroupMmsMessage(
  id: 3,
  idKey: 'g3',
  externalId: null,
  conversationId: 2,
  fromPhoneNumber: '+1404',
  sendingStatus: SmsSendingStatus.values.first,
  content: 'hi',
  createdAt: _at,
  updatedAt: _at,
  deletedAt: null,
);

void main() {
  late _MockSmsRepository sms;
  late _MockGroupMmsRepository groups;
  late _MockSmsOutboxRepository smsOutbox;
  late _MockGroupMmsOutboxRepository groupOutbox;
  late _MockConversationOutboxRepository conversationOutbox;

  setUp(() {
    sms = _MockSmsRepository();
    groups = _MockGroupMmsRepository();
    smsOutbox = _MockSmsOutboxRepository();
    groupOutbox = _MockGroupMmsOutboxRepository();
    when(() => smsOutbox.watchOutboxMessages()).thenAnswer((_) => Stream.value(const []));
    when(() => groupOutbox.watchOutboxMessages()).thenAnswer((_) => Stream.value(const []));
    conversationOutbox = _MockConversationOutboxRepository();
    when(() => conversationOutbox.watchActions()).thenAnswer((_) => Stream.value(const []));
  });

  SmsConversationsCubit cubit() => SmsConversationsCubit(sms, groups, smsOutbox, groupOutbox, conversationOutbox);

  test('the list waits for every source, then follows each', () async {
    final smsLists = StreamController<List<(SmsConversation, SmsMessage?)>>();
    final groupLists = StreamController<List<(GroupMmsConversation, GroupMmsMessage?)>>();
    when(() => sms.watchConversationsWithLastMessages()).thenAnswer((_) => smsLists.stream);
    when(() => groups.watchConversationsWithLastMessages()).thenAnswer((_) => groupLists.stream);
    final subject = cubit();

    smsLists.add([(_conversation, null)]);
    await pumpEventQueue();
    expect(subject.state.initialising, isTrue);

    groupLists.add([(_group, _groupMessage)]);
    await pumpEventQueue();
    expect(subject.state.initialising, isFalse);
    expect(subject.state.conversations.map((e) => e.conversation.id), [1]);
    expect(subject.state.groups.map((e) => e.conversation.id), [2]);

    smsLists.add(const []);
    await pumpEventQueue();
    expect(subject.state.conversations, isEmpty);
    expect(subject.state.groups, hasLength(1));

    await subject.close();
  });

  test('a conversation with a delete queued is out of the list', () async {
    when(() => sms.watchConversationsWithLastMessages()).thenAnswer((_) => Stream.value([(_conversation, null)]));
    when(() => groups.watchConversationsWithLastMessages()).thenAnswer((_) => Stream.value([(_group, _groupMessage)]));
    when(() => conversationOutbox.watchActions()).thenAnswer(
      (_) => Stream.value(const [
        ConversationOutboxAction(
          kind: ConversationKind.sms,
          conversationId: 1,
          action: ConversationOutboxActionType.delete,
        ),
      ]),
    );
    final subject = cubit();

    await pumpEventQueue();

    expect(subject.state.conversations, isEmpty);
    expect(subject.state.groups.map((e) => e.conversation.id), [2]);
    await subject.close();
  });
}
