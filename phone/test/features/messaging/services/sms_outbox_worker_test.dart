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
enum _Answer { ok, error }

/// A Phoenix server (v2 frames) on a local port that joins every topic and
/// answers every other push as the test says, as in the chat outbox test: the
/// worker talks to it through a real socket, so what is exercised is the wire
/// the app really uses.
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
          case _Answer.ok:
            return reply('ok', _answer(topic, event, payload.cast<String, dynamic>()));
        }
      });
    });
  }

  Map<String, dynamic> _answer(String topic, String event, Map<String, dynamic> payload) {
    // The cursor's answer carries nothing the app reads.
    if (event != _newEvent) return const <String, dynamic>{};

    final now = DateTime.now().toUtc().toIso8601String();
    // A repeated idempotency key is answered with the message already stored,
    // the way the real server does.
    final key = payload['idempotency_key'] as String;
    return _storedByKey.putIfAbsent(
      key,
      () => {
        'id': _nextId++,
        'idempotency_key': key,
        'external_id': null,
        'sms_conversation_id': int.parse(topic.split(':').last),
        'from_phone_number': _us,
        'to_phone_number': payload['to_phone_number'],
        'sending_status': 'sent',
        'content': payload['content'],
        'inserted_at': now,
        'updated_at': now,
      },
    );
  }

  Future<void> stop() => _server.close(force: true);
}

/// An outbox whose reads fail while [failReads] is above zero, as a database
/// that is busy or closing would.
class _FlakyOutbox extends SmsOutboxRepository {
  _FlakyOutbox({required super.appDatabase});

  var failReads = 0;

  @override
  Future<List<SmsOutboxMessageEntry>> getOutboxMessages() async {
    if (failReads > 0) {
      failReads--;
      throw StateError('database is busy');
    }
    return super.getOutboxMessages();
  }
}

/// A store whose writes of messages fail while [failWrites] is above zero.
class _FlakySms extends SmsRepository {
  _FlakySms({required super.appDatabase});

  var failWrites = 0;

  @override
  Future<void> upsertMessage(SmsMessage message, {bool silent = false}) async {
    if (failWrites > 0) {
      failWrites--;
      throw StateError('database is busy');
    }
    return super.upsertMessage(message, silent: silent);
  }
}

const _conversationId = 7;
const _us = '+12025550101';
const _them = '+12025550103';
const _newEvent = 'sms:message:new';
const _cursorEvent = 'sms:conversation:cursor:set';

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
    core = _FakeCore(answerFor);
    await core.start();
    socket = PhoenixSocket(core.url, socketOptions: PhoenixSocketOptions(timeout: const Duration(milliseconds: 300)));
    await socket.connect();
    await socket.createUserChannel('me').join().future;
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

  Future<bool> outboxIsEmpty() async => (await outbox.getOutboxMessages()).isEmpty;

  const message = SmsOutboxMessageEntry(
    idKey: 'k1',
    fromPhoneNumber: _us,
    toPhoneNumber: _them,
    content: 'hi',
    conversationId: _conversationId,
  );

  test('a sent message whose answer cannot be stored leaves the outbox and is not sent again', () async {
    await start((_) => _Answer.ok);
    final flaky = _FlakySms(appDatabase: db)..failWrites = 1;
    worker = SmsOutboxWorker(socket, flaky, outbox, pause: const Duration(milliseconds: 10));
    await outbox.upsertOutboxMessage(message);
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
    expect(core.count(_newEvent), 1);
    // The core has the message; the store did fail, and the next sync of the
    // conversation brings it.
    expect(await sms.getMessageHistory(_conversationId), isEmpty);
  });

  test('a read cursor the core keeps failing is dropped after seven sends', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxReadCursor(
      SmsOutboxReadCursorEntry(conversationId: _conversationId, time: DateTime.now()),
    );
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxReadCursors()).isEmpty), isTrue);
    expect(core.count(_cursorEvent), 7);
    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
  });

  test('a pass that fails leaves the next pass to send the outbox', () async {
    await start((_) => _Answer.ok);
    final flaky = _FlakyOutbox(appDatabase: db)..failReads = 1;
    worker = SmsOutboxWorker(socket, sms, flaky, pause: const Duration(milliseconds: 10));
    await outbox.upsertOutboxMessage(message);
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(core.count(_newEvent), 1);
  });
}
