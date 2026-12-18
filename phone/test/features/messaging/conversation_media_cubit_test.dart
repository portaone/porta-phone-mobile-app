import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';

import 'conversation_screen_harness.dart';

class _MockPhoenixChannel extends Mock implements PhoenixChannel {}

class _MockPush extends Mock implements Push {}

/// An item of the core's answer: message [messageId] at [at], one file.
Map<String, dynamic> _item(String id, int messageId, DateTime at, {String kind = 'image'}) => {
  'message_id': messageId,
  'created_at': at.toIso8601String(),
  'attachment': {'id': id, 'kind': kind, 'status': 'ready', 'position': 0},
};

void main() {
  late MockPhoenixSocket socket;
  late _MockPhoenixChannel channel;

  /// What the core answers, by the tab (its first kind) and the time of the
  /// page asked for (null for the first): items, or a failure.
  late Map<(String, String?), Object> answers;

  /// The pages asked for, in order, as (first kind, created_before).
  late List<(String, String?)> asked;

  final t0 = DateTime.utc(2026, 12, 18, 12);
  DateTime at(int minutesBefore) => t0.subtract(Duration(minutes: minutesBefore));

  setUp(() {
    socket = MockPhoenixSocket();
    channel = _MockPhoenixChannel();
    answers = {};
    asked = [];
    when(() => channel.state).thenReturn(PhoenixChannelState.joined);
    when(() => channel.topic).thenReturn('chat:42');
    when(() => socket.channels).thenReturn({'chat:42': channel});
    when(() => channel.push(any(), any())).thenAnswer((invocation) {
      final payload = invocation.positionalArguments[1] as Map<String, dynamic>;
      final key = ((payload['kinds'] as List).first as String, payload['created_before'] as String?);
      asked.add(key);
      final push = _MockPush();
      final answer = answers[key] ?? const <Map<String, dynamic>>[];
      if (answer is List) {
        when(() => push.future).thenAnswer((_) async => PushResponse(status: 'ok', response: {'data': answer}));
      } else {
        when(() => push.future).thenAnswer((_) async => throw answer);
      }
      return push;
    });
  });

  Future<ConversationMediaCubit> open({int pageSize = 2}) async {
    final cubit = ConversationMediaCubit(socket, kind: ConversationKind.chat, conversationId: 42, pageSize: pageSize);
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  List<String> ids(ConversationMediaTabState page) => [for (final item in page.items) item.attachment.id];

  test('the two tabs are asked on the chat channel by their kinds, each its own first page', () async {
    answers[('image', null)] = [_item('p1', 9, at(1)), _item('p2', 8, at(2))];
    answers[('document', null)] = [_item('f1', 7, at(3), kind: 'document')];

    final cubit = await open();

    verify(() => channel.push('attachment:history', any())).called(2);
    expect(cubit.state.media.status, ConversationMediaStatus.ready);
    expect(ids(cubit.state.media), ['p1', 'p2']);
    expect(cubit.state.media.endReached, isFalse, reason: 'a full page may have more behind it');
    expect(cubit.state.files.status, ConversationMediaStatus.ready);
    expect(ids(cubit.state.files), ['f1']);
    expect(cubit.state.files.endReached, isTrue, reason: 'a page short of the limit is the last');
  });

  test('the next page is asked before the time of the last item and added to the end', () async {
    answers[('image', null)] = [_item('p1', 9, at(1)), _item('p2', 8, at(2))];
    answers[('image', at(2).toIso8601String())] = [_item('p3', 7, at(3))];

    final cubit = await open();
    await cubit.fetchMore(ConversationAttachmentsTab.media);

    expect(asked.last, ('image', at(2).toIso8601String()));
    expect(ids(cubit.state.media), ['p1', 'p2', 'p3']);
    expect(cubit.state.media.endReached, isTrue);
    expect(cubit.state.media.fetchingMore, isFalse);

    // Nothing older: no more asks.
    final before = asked.length;
    await cubit.fetchMore(ConversationAttachmentsTab.media);
    expect(asked.length, before);
  });

  test('a first page that failed is an error, not an empty tab, and a retry reads it again', () async {
    answers[('image', null)] = Exception('offline');
    answers[('document', null)] = [_item('f1', 7, at(3), kind: 'document')];

    final cubit = await open();
    expect(cubit.state.media.status, ConversationMediaStatus.error);
    expect(cubit.state.files.status, ConversationMediaStatus.ready, reason: 'the tabs fail apart');

    answers[('image', null)] = [_item('p1', 9, at(1))];
    await cubit.retry(ConversationAttachmentsTab.media);

    expect(cubit.state.media.status, ConversationMediaStatus.ready);
    expect(ids(cubit.state.media), ['p1']);
  });

  test('a next page that failed keeps the list and is retried from where it stopped', () async {
    answers[('image', null)] = [_item('p1', 9, at(1)), _item('p2', 8, at(2))];
    answers[('image', at(2).toIso8601String())] = Exception('timeout');

    final cubit = await open();
    await cubit.fetchMore(ConversationAttachmentsTab.media);

    expect(cubit.state.media.moreFailed, isTrue);
    expect(ids(cubit.state.media), ['p1', 'p2']);

    answers[('image', at(2).toIso8601String())] = [_item('p3', 7, at(3))];
    await cubit.retry(ConversationAttachmentsTab.media);

    expect(cubit.state.media.moreFailed, isFalse);
    expect(ids(cubit.state.media), ['p1', 'p2', 'p3']);
  });

  test('without the joined channel of the conversation both tabs say they could not load', () async {
    when(() => channel.state).thenReturn(PhoenixChannelState.errored);

    final cubit = await open();

    verifyNever(() => channel.push(any(), any()));
    expect(cubit.state.media.status, ConversationMediaStatus.error);
    expect(cubit.state.files.status, ConversationMediaStatus.error);
  });

  test('an SMS conversation and a group ask on their own channels by their own events', () async {
    final sms = _MockPhoenixChannel();
    final group = _MockPhoenixChannel();
    for (final (topic, other) in [('chat:sms:42', sms), ('chat:group_mms:42', group)]) {
      when(() => other.state).thenReturn(PhoenixChannelState.joined);
      when(() => other.topic).thenReturn(topic);
      final push = _answeringEmpty();
      when(() => other.push(any(), any())).thenReturn(push);
    }
    when(() => socket.channels).thenReturn({'chat:sms:42': sms, 'chat:group_mms:42': group});

    final smsCubit = ConversationMediaCubit(socket, kind: ConversationKind.sms, conversationId: 42);
    final groupCubit = ConversationMediaCubit(socket, kind: ConversationKind.groupMms, conversationId: 42);
    addTearDown(smsCubit.close);
    addTearDown(groupCubit.close);
    await pumpEventQueue();

    verify(() => sms.push('sms:attachment:history', any())).called(2);
    verify(() => group.push('group_mms:attachment:history', any())).called(2);
    expect(smsCubit.state.media.items, isEmpty);
    expect(smsCubit.state.media.status, ConversationMediaStatus.ready);
  });
}

Push _answeringEmpty() {
  final push = _MockPush();
  when(() => push.future).thenAnswer((_) async => PushResponse(status: 'ok', response: {'data': []}));
  return push;
}
