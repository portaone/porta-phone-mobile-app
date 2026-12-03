import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/chats_outbox_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// How the fake server answers a push.
enum _Answer { ok, error, silent }

/// A Phoenix server (v2 frames) on a local port: it joins every topic and
/// answers every other push as the test says, recording what was pushed. The
/// worker talks to it through a real socket, so what is exercised is the wire
/// the app really uses, not a stub of it.
class _FakeCore {
  _FakeCore(this.answerFor);

  _Answer Function(String event) answerFor;
  final pushes = <({String event, String? idKey})>[];
  final _storedByKey = <String, Map<String, dynamic>>{};
  var _nextId = 1000;
  late final HttpServer _server;

  String get url => 'ws://127.0.0.1:${_server.port}/messaging/v1/websocket';

  int count(String event) => pushes.where((p) => p.event == event).length;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final ws = await WebSocketTransformer.upgrade(request);
      ws.listen((raw) {
        final frame = jsonDecode(raw as String) as List<dynamic>;
        final [joinRef, ref, topic as String, event as String, payload as Map] = frame;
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
        pushes.add((event: event, idKey: payload['idempotency_key'] as String?));
        switch (answerFor(event)) {
          case _Answer.silent:
            return;
          case _Answer.error:
            return reply('error', {'code': 'internal_server_error'});
          case _Answer.ok:
            return reply('ok', _message(topic, event, payload.cast<String, dynamic>()));
        }
      });
    });
  }

  Map<String, dynamic> _message(String topic, String event, Map<String, dynamic> payload) {
    final chatId = int.parse(topic.split(':').last);
    final now = DateTime.now().toUtc().toIso8601String();
    if (event == 'message:new') {
      // The server answers a repeated idempotency key with the message it
      // already stored, the way the real one does.
      final key = payload['idempotency_key'] as String;
      return _storedByKey.putIfAbsent(
        key,
        () => {
          'id': _nextId++,
          'idempotency_key': key,
          'sender_id': 'me',
          'chat_id': chatId,
          'content': payload['content'],
          'created_at': now,
          'updated_at': now,
        },
      );
    }
    return {
      'id': int.parse(event.split(':').last),
      'idempotency_key': 'sent-1',
      'sender_id': 'me',
      'chat_id': chatId,
      'content': event.startsWith('message:edit') ? payload['new_content'] : '',
      'created_at': now,
      'updated_at': now,
      if (event.startsWith('message:edit')) 'edited_at': now,
      if (event.startsWith('message:delete')) 'deleted_at': now,
    };
  }

  Future<void> stop() => _server.close(force: true);
}

const _chatId = 7;
const _sentId = 501;
const _newEvent = 'message:new';
const _editEvent = 'message:edit:$_sentId';
const _deleteEvent = 'message:delete:$_sentId';

void main() {
  late AppDatabase db;
  late ChatsRepository chats;
  late ChatsOutboxRepository outbox;
  late _FakeCore core;
  late PhoenixSocket socket;
  late ChatsOutboxWorker worker;

  Future<void> start(_Answer Function(String event) answerFor, {bool join = true}) async {
    db = AppDatabase(NativeDatabase.memory());
    chats = ChatsRepository(appDatabase: db);
    outbox = ChatsOutboxRepository(appDatabase: db);
    final now = DateTime.now();
    await chats.upsertChat(
      Chat(
        id: _chatId,
        type: ChatType.direct,
        name: null,
        createdAt: now,
        updatedAt: now,
        members: const [
          ChatMember(id: 1, chatId: _chatId, userId: 'me', groupAuthorities: null),
          ChatMember(id: 2, chatId: _chatId, userId: 'peer', groupAuthorities: null),
        ],
      ),
    );
    await chats.upsertMessage(
      ChatMessage(
        id: _sentId,
        idKey: 'sent-1',
        senderId: 'me',
        chatId: _chatId,
        replyToId: null,
        forwardFromId: null,
        authorId: null,
        content: 'original text',
        createdAt: now,
        updatedAt: now,
        editedAt: null,
        deletedAt: null,
      ),
    );
    core = _FakeCore(answerFor);
    await core.start();
    // A short push timeout stands for a server that does not answer, so a lost
    // answer costs the test a fraction of a second instead of ten.
    socket = PhoenixSocket(core.url, socketOptions: PhoenixSocketOptions(timeout: const Duration(milliseconds: 300)));
    await socket.connect();
    final channel = socket.createChatChannel(_chatId);
    if (join) await channel.join().future;
    worker = ChatsOutboxWorker(socket, chats, outbox, pause: const Duration(milliseconds: 10));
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

  group('a send the server refuses every time', () {
    test('a message is dropped after seven sends', () async {
      await start((_) => _Answer.error);
      await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
      worker.init();

      expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
      expect(core.count(_newEvent), 7);
    });

    test('an edit is dropped after seven sends and the message keeps its text', () async {
      await start((_) => _Answer.error);
      await outbox.upsertOutboxMessageEdit(
        const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'new text'),
      );
      worker.init();

      expect(await eventually(() async => (await outbox.getChatOutboxMessageEdits()).isEmpty), isTrue);
      expect(core.count(_editEvent), 7);
      expect((await chats.getMessageById(_sentId))?.content, 'original text');
    });

    test('a delete is dropped after seven sends and the message stays', () async {
      await start((_) => _Answer.error);
      await outbox.upsertOutboxMessageDelete(
        const ChatOutboxMessageDeleteEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId),
      );
      worker.init();

      expect(await eventually(() async => (await outbox.getChatOutboxMessageDeletes()).isEmpty), isTrue);
      expect(core.count(_deleteEvent), 7);
      expect((await chats.getMessageById(_sentId))?.deletedAt, isNull);
    });
  });

  test('while the chat is not joined nothing is sent and no attempt is spent; once joined it goes once', () async {
    await start((_) => _Answer.ok, join: false);
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect((await outbox.getChatOutboxMessages()).single.sendAttempts, 0);
    expect(core.pushes, isEmpty);

    await socket.getChatChannel(_chatId)!.join().future;

    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
    expect(core.count(_newEvent), 1);
  });

  test('a send whose answer was lost goes again with the same idempotency key', () async {
    var answered = false;
    await start((event) {
      if (event != _newEvent || answered) return _Answer.ok;
      answered = true;
      return _Answer.silent;
    });
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();

    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
    expect(core.pushes.map((p) => p.idKey), ['k1', 'k1']);
    expect((await chats.getMessageHistory(_chatId)).where((m) => m.idKey == 'k1'), hasLength(1));
  });
}
