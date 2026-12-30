import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/outbox/conversation_outbox_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// A Phoenix server (v2 frames) on a local port that joins every topic and
/// answers every other push ok or with `forbidden`, recording what was pushed,
/// as in the chat outbox test: the worker talks to it through a real socket.
class _FakeCore {
  _FakeCore({this.refuse = false});

  bool refuse;
  final pushes = <String>[];
  late final HttpServer _server;

  String get url => 'ws://127.0.0.1:${_server.port}/messaging/v1/websocket';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final ws = await WebSocketTransformer.upgrade(request);
      ws.listen((raw) {
        final [joinRef, ref, topic as String, event as String, _] = jsonDecode(raw as String) as List;
        void reply(String status, Object response) => ws.add(
          jsonEncode([
            joinRef,
            ref,
            topic,
            'phx_reply',
            {'status': status, 'response': response},
          ]),
        );
        if (event == 'phx_join' || event == 'phx_leave' || event == 'heartbeat') return reply('ok', {});
        pushes.add('$topic $event');
        if (refuse) return reply('error', {'code': 'forbidden'});
        reply('ok', event == 'group_mms:conversation:clear' ? {'cleared_before': _now.toUtc().toIso8601String()} : {});
      });
    });
  }

  Future<void> stop() => _server.close(force: true);
}

final _now = DateTime.now();

void main() {
  late AppDatabase db;
  late ChatsRepository chats;
  late SmsRepository sms;
  late GroupMmsRepository groups;
  late ConversationOutboxRepository outbox;
  late _FakeCore core;
  late PhoenixSocket socket;
  late ConversationOutboxWorker worker;

  Future<void> start({bool refuse = false}) async {
    db = AppDatabase(NativeDatabase.memory());
    chats = ChatsRepository(appDatabase: db);
    sms = SmsRepository(appDatabase: db);
    groups = GroupMmsRepository(appDatabase: db);
    outbox = ConversationOutboxRepository(appDatabase: db);
    await chats.upsertChat(
      Chat(id: 7, type: ChatType.direct, name: null, createdAt: _now, updatedAt: _now, members: const []),
    );
    await sms.upsertConversation(
      SmsConversation(id: 8, firstPhoneNumber: '+1202', secondPhoneNumber: '+1303', createdAt: _now, updatedAt: _now),
    );
    await groups.upsertConversation(
      GroupMmsConversation(
        id: 9,
        phoneNumbers: const ['+1202', '+1303', '+1404'],
        readOnly: false,
        createdAt: _now,
        updatedAt: _now,
      ),
    );
    core = _FakeCore(refuse: refuse);
    await core.start();
    socket = PhoenixSocket(core.url, socketOptions: PhoenixSocketOptions(timeout: const Duration(milliseconds: 300)));
    await socket.connect();
    await socket.createChatChannel(7).join().future;
    await socket.createSmsConversationChannel(8).join().future;
    await socket.createGroupMmsChannel(9).join().future;
    worker = ConversationOutboxWorker(socket, chats, sms, groups, outbox, pause: const Duration(milliseconds: 10));
  }

  tearDown(() async {
    worker.dispose();
    socket.dispose();
    await core.stop();
    await db.close();
  });

  Future<bool> eventually(Future<bool> Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      if (await condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return condition();
  }

  test('each kind is carried out on its channel, then goes from this device and from the queue', () async {
    await start();
    await outbox.enqueue(ConversationKind.chat, 7, ConversationOutboxActionType.delete);
    await outbox.enqueue(ConversationKind.sms, 8, ConversationOutboxActionType.delete);
    await outbox.enqueue(ConversationKind.groupMms, 9, ConversationOutboxActionType.clear);
    worker.init();

    expect(await eventually(() async => (await outbox.getActions()).isEmpty), isTrue);
    expect(
      core.pushes,
      containsAll([
        'chat:7 chat:delete',
        'chat:sms:8 sms:conversation:delete',
        'chat:group_mms:9 group_mms:conversation:clear',
      ]),
    );
    expect(await chats.getChat(7), isNull);
    expect(await sms.getConversation(8), isNull);
  });

  test('a leave of a group chat is sent as a leave', () async {
    await start();
    await outbox.enqueue(ConversationKind.chat, 7, ConversationOutboxActionType.leave);
    worker.init();

    expect(await eventually(() async => (await outbox.getActions()).isEmpty), isTrue);
    expect(core.pushes, ['chat:7 chat:member:leave']);
  });

  test('a refused action is dropped and the conversation stays', () async {
    await start(refuse: true);
    await outbox.enqueue(ConversationKind.chat, 7, ConversationOutboxActionType.delete);
    worker.init();

    expect(await eventually(() async => (await outbox.getActions()).isEmpty), isTrue);
    expect(core.pushes, ['chat:7 chat:delete']);
    expect(await chats.getChat(7), isNotNull);
  });
}
