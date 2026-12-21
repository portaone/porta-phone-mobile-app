import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockSmsRepository extends Mock implements SmsRepository {}

class _MockSmsOutboxRepository extends Mock implements SmsOutboxRepository {}

class _MockConversationOutboxRepository extends Mock implements ConversationOutboxRepository {}

final _at = DateTime(2026, 12, 14, 12);

final _conversation = SmsConversation(
  id: 1,
  firstPhoneNumber: '+1202',
  secondPhoneNumber: '+1303',
  createdAt: _at,
  updatedAt: _at,
);

void main() {
  late _MockSmsRepository sms;
  late _MockSmsOutboxRepository smsOutbox;
  late _MockConversationOutboxRepository conversationOutbox;

  setUp(() {
    sms = _MockSmsRepository();
    smsOutbox = _MockSmsOutboxRepository();
    when(() => smsOutbox.watchOutboxMessages()).thenAnswer((_) => Stream.value(const []));
    conversationOutbox = _MockConversationOutboxRepository();
    when(() => conversationOutbox.watchActions()).thenAnswer((_) => Stream.value(const []));
  });

  SmsConversationsCubit cubit() => SmsConversationsCubit(sms, smsOutbox, conversationOutbox);

  test('the list waits for every source, then follows each', () async {
    final smsLists = StreamController<List<(SmsConversation, SmsMessage?)>>();
    final actions = StreamController<List<ConversationOutboxAction>>();
    when(() => sms.watchConversationsWithLastMessages()).thenAnswer((_) => smsLists.stream);
    when(() => conversationOutbox.watchActions()).thenAnswer((_) => actions.stream);
    final subject = cubit();

    smsLists.add([(_conversation, null)]);
    await pumpEventQueue();
    expect(subject.state.initialising, isTrue);

    actions.add(const []);
    await pumpEventQueue();
    expect(subject.state.initialising, isFalse);
    expect(subject.state.conversations.map((e) => e.conversation.id), [1]);

    smsLists.add(const []);
    await pumpEventQueue();
    expect(subject.state.conversations, isEmpty);

    await subject.close();
  });

  test('a conversation with a delete queued is out of the list', () async {
    when(() => sms.watchConversationsWithLastMessages()).thenAnswer((_) => Stream.value([(_conversation, null)]));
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
    await subject.close();
  });
}
