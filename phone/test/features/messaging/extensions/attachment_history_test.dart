import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/models/models.dart';

class _MockPhoenixChannel extends Mock implements PhoenixChannel {}

class _MockPush extends Mock implements Push {}

Map<String, dynamic> _item(int messageId, String createdAt, Map<String, dynamic> attachment) => {
  'message_id': messageId,
  'created_at': createdAt,
  'attachment': attachment,
};

Map<String, dynamic> _attachment(String id, {String kind = 'image'}) => {
  'id': id,
  'kind': kind,
  'status': 'ready',
  'position': 0,
  'file_name': '$id.bin',
  'size': 10,
};

void main() {
  late _MockPhoenixChannel channel;
  late _MockPush push;

  setUp(() {
    channel = _MockPhoenixChannel();
    push = _MockPush();
    when(() => channel.topic).thenReturn('chat:42');
    when(() => channel.push(any(), any())).thenReturn(push);
  });

  void answers(Object? response, {String status = 'ok'}) {
    when(() => push.future).thenAnswer((_) async => PushResponse(status: status, response: response));
  }

  Map<String, dynamic> sent(String event) =>
      verify(() => channel.push(event, captureAny())).captured.single as Map<String, dynamic>;

  test('each kind of conversation asks by its own event', () async {
    answers({'data': []});
    const kinds = [AttachmentKind.image, AttachmentKind.video];

    await channel.chatAttachmentHistory(kinds, 60);
    await channel.smsAttachmentHistory(kinds, 60);
    await channel.groupMmsAttachmentHistory(kinds, 60);

    verify(() => channel.push('attachment:history', any())).called(1);
    verify(() => channel.push('sms:attachment:history', any())).called(1);
    verify(() => channel.push('group_mms:attachment:history', any())).called(1);
  });

  test('the request names the kinds and the limit, and the time of the next page in UTC', () async {
    answers({'data': []});

    await channel.chatAttachmentHistory([AttachmentKind.document, AttachmentKind.contact], 30);
    expect(sent('attachment:history'), {
      'kinds': ['document', 'contact'],
      'limit': 30,
    });

    await channel.chatAttachmentHistory(
      [AttachmentKind.image],
      30,
      createdBefore: DateTime.utc(2026, 12, 17, 9, 41, 7, 123, 456),
    );
    expect(sent('attachment:history'), {
      'kinds': ['image'],
      'limit': 30,
      'created_before': '2026-12-17T09:41:07.123456Z',
    });
  });

  test('the answer is read in its order; an unknown kind is a file and an unreadable entry is left out', () async {
    answers({
      'data': [
        _item(9, '2026-12-17T09:41:07.123456Z', _attachment('a')),
        _item(9, '2026-12-17T09:41:07.123456Z', _attachment('b', kind: 'hologram')),
        {'message_id': 8, 'created_at': 'yesterday', 'attachment': _attachment('c')},
        {
          'message_id': 7,
          'created_at': '2026-12-16T10:00:00Z',
          'attachment': {'id': 'd'},
        },
        'not an entry',
        _item(6, '2026-12-16T09:00:00Z', _attachment('e', kind: 'video')),
      ],
    });

    final items = await channel.smsAttachmentHistory([AttachmentKind.image], 60);

    expect(items.map((item) => item.attachment.id), ['a', 'b', 'e']);
    expect(items[0].messageId, 9);
    expect(items[0].createdAt, DateTime.utc(2026, 12, 17, 9, 41, 7, 123, 456));
    expect(items[1].attachment.kind, AttachmentKind.file);
    expect(items[1].attachment.kindName, 'hologram');
    expect(items[2].attachment.kind, AttachmentKind.video);
  });

  test('a refusal of the core comes as its code', () async {
    answers({'code': 'invalid_kinds'}, status: 'error');

    await expectLater(
      channel.groupMmsAttachmentHistory([AttachmentKind.image], 60),
      throwsA(isA<MessagingSocketException>().having((e) => e.code, 'code', 'invalid_kinds')),
    );
  });

  test('an answer with no list is an error, not an empty page', () async {
    answers({'something': 'else'});

    await expectLater(
      channel.chatAttachmentHistory([AttachmentKind.image], 60),
      throwsA(isA<MessagingSocketException>()),
    );
  });
}
