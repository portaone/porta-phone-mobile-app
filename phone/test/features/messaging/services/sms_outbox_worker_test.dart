import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/sms_outbox_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// How the fake server answers a push.
enum _Answer { ok, error, forbidden }

/// A Phoenix server (v2 frames) on a local port that joins every topic and
/// answers every other push as the test says, as in the chat outbox test: the
/// worker talks to it through a real socket.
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
        final [joinRef, ref, topic as String, event as String, payload as Map] = jsonDecode(raw as String) as List;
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
          case _Answer.error:
            return reply('error', {'code': 'internal_server_error'});
          case _Answer.forbidden:
            return reply('error', {'code': 'forbidden'});
          case _Answer.ok:
            return reply('ok', _message(event, payload.cast<String, dynamic>()));
        }
      });
    });
  }

  Map<String, dynamic> _message(String event, Map<String, dynamic> payload) {
    final now = DateTime.now().toUtc().toIso8601String();
    if (event == _newEvent) {
      // A repeated idempotency key is answered with the message already
      // stored, the way the real server does.
      final key = payload['idempotency_key'] as String;
      return _storedByKey.putIfAbsent(key, () => _stored(_nextId++, key, payload['content'] as String, now));
    }
    return {..._stored(_sentId, 'sent-1', 'hello', now), 'deleted_at': now};
  }

  Map<String, dynamic> _stored(int id, String key, String content, String now) => {
    'id': id,
    'idempotency_key': key,
    'external_id': null,
    'sms_conversation_id': _conversationId,
    'from_phone_number': _us,
    'to_phone_number': _them,
    'sending_status': 'sent',
    'content': content,
    'inserted_at': now,
    'updated_at': now,
  };

  Future<void> stop() => _server.close(force: true);
}

const _conversationId = 7;
const _sentId = 501;
const _us = '+12025550101';
const _them = '+12025550103';
const _newEvent = 'sms:message:new';
const _deleteEvent = 'sms:message:delete:$_sentId';

void main() {
  late AppDatabase db;
  late SmsRepository sms;
  late SmsOutboxRepository outbox;
  late _FakeCore core;
  late PhoenixSocket socket;
  late SmsOutboxWorker worker;

  Future<void> start(_Answer Function(String event) answerFor) async {
    db = AppDatabase(NativeDatabase.memory());
    sms = SmsRepository(appDatabase: db);
    outbox = SmsOutboxRepository(appDatabase: db);
    final now = DateTime.now();
    await sms.upsertConversation(
      SmsConversation(
        id: _conversationId,
        firstPhoneNumber: _us,
        secondPhoneNumber: _them,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await sms.upsertMessage(
      SmsMessage(
        id: _sentId,
        idKey: 'sent-1',
        externalId: null,
        conversationId: _conversationId,
        fromPhoneNumber: _us,
        toPhoneNumber: _them,
        sendingStatus: SmsSendingStatus.sent,
        content: 'hello',
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      ),
    );
    core = _FakeCore(answerFor);
    await core.start();
    socket = PhoenixSocket(core.url, socketOptions: PhoenixSocketOptions(timeout: const Duration(milliseconds: 300)));
    await socket.connect();
    await socket.createSmsConversationChannel(_conversationId).join().future;
    worker = SmsOutboxWorker(socket, sms, outbox, pause: const Duration(milliseconds: 10));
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

  Future<int> pushesDuring(Duration period) async {
    final before = core.pushes.length;
    await Future<void>.delayed(period);
    return core.pushes.length - before;
  }

  SmsOutboxMessageEntry message(String key) => SmsOutboxMessageEntry(
    idKey: key,
    fromPhoneNumber: _us,
    toPhoneNumber: _them,
    content: 'hi',
    conversationId: _conversationId,
    createdAt: DateTime.now(),
  );

  test('a message the server keeps refusing is kept as failed after seven sends and not sent again', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
    expect(core.count(_newEvent), 7);
    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
  });

  test('a forbidden delete is failed after its first send and the message stays', () async {
    await start((_) => _Answer.forbidden);
    await outbox.upsertOutboxMessageDelete(
      const SmsOutboxMessageDeleteEntry(id: _sentId, idKey: 'sent-1', conversationId: _conversationId),
    );
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessageDeletes()).single.isFailed), isTrue);
    expect(core.count(_deleteEvent), 1);
    expect((await sms.getMessageHistory(_conversationId)).single.deletedAt, isNull);
  });

  test('a failed message sent again by the user goes with the same key and is stored', () async {
    var refuse = true;
    await start((_) => refuse ? _Answer.forbidden : _Answer.ok);
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();
    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);

    refuse = false;
    await outbox.upsertOutboxMessage((await outbox.getOutboxMessages()).single.retry());

    expect(await eventually(() async => (await outbox.getOutboxMessages()).isEmpty), isTrue);
    expect(core.pushes.map((p) => p.idKey).toSet(), {'k1'});
    expect((await sms.getMessageHistory(_conversationId)).map((m) => m.idKey), contains('k1'));
  });

  test('a failed message the server turns out to have stored is dropped when that message arrives', () async {
    await start((_) => _Answer.forbidden);
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();
    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);

    final now = DateTime.now();
    await sms.upsertMessage(
      SmsMessage(
        id: 900,
        idKey: 'k1',
        externalId: null,
        conversationId: _conversationId,
        fromPhoneNumber: _us,
        toPhoneNumber: _them,
        sendingStatus: SmsSendingStatus.sent,
        content: 'hi',
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      ),
    );

    expect(await eventually(() async => (await outbox.getOutboxMessages()).isEmpty), isTrue);
  });
}
