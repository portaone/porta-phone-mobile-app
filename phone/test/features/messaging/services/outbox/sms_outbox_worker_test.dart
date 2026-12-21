import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/outbox/sms_outbox_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../attachments_fixtures.dart';

/// How the fake server answers a push.
enum _Answer { ok, error, forbidden, attachmentGone, mmsTooLarge, silent, drop }

/// A Phoenix server (v2 frames) on a local port that joins every topic and
/// answers every other push as the test says, as in the chat and group outbox
/// tests: the worker talks to it through a real socket, so the topic a send
/// goes on and its payload are what the app really puts on the wire.
class _FakeCore {
  _FakeCore(this.answerFor);

  _Answer Function(String event) answerFor;

  /// Awaited before a push is answered: what happens on the device while a
  /// send is out.
  Future<void> Function()? whileOut;

  final pushes = <({String topic, String event, String? idKey, Map<String, dynamic> payload})>[];
  final _storedByKey = <String, Map<String, dynamic>>{};
  var _nextId = 1000;
  late final HttpServer _server;

  String get url => 'ws://127.0.0.1:${_server.port}/messaging/v1/websocket';

  int count(String event) => pushes.where((p) => p.event == event).length;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final ws = await WebSocketTransformer.upgrade(request);
      ws.listen((raw) async {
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
        pushes.add((
          topic: topic,
          event: event,
          idKey: payload['idempotency_key'] as String?,
          payload: payload.cast<String, dynamic>(),
        ));
        final answer = answerFor(event);
        await whileOut?.call();
        switch (answer) {
          case _Answer.silent:
            return;
          case _Answer.drop:
            // The connection goes away under the push, as on a network drop.
            await ws.close();
            return;
          case _Answer.error:
            return reply('error', {'code': 'internal_server_error'});
          case _Answer.forbidden:
            return reply('error', {'code': 'forbidden'});
          case _Answer.attachmentGone:
            return reply('error', {'code': 'attachment_not_found'});
          case _Answer.mmsTooLarge:
            return reply('error', {'code': 'mms_media_too_large'});
          case _Answer.ok:
            return reply('ok', _answer(topic, event, payload.cast<String, dynamic>()));
        }
      });
    });
  }

  Map<String, dynamic> _answer(String topic, String event, Map<String, dynamic> payload) {
    final now = DateTime.now().toUtc().toIso8601String();
    // The cursor's answer carries nothing the app reads.
    if (event == _cursorEvent) return const <String, dynamic>{};
    if (event != _newEvent) {
      return {..._stored(_sentId, 'sent-1', _conversationId, _them, 'hello', now), 'deleted_at': now};
    }

    // On the user topic the core finds or makes the conversation of the two
    // numbers and answers with it; on a conversation's topic the message alone.
    final onUserTopic = topic == _userTopic;
    final conversationId = onUserTopic ? _newConversationId : int.parse(topic.split(':').last);
    final to = payload['to_phone_number'] as String;
    // A repeated idempotency key is answered with the message already
    // stored, the way the real server does.
    final key = payload['idempotency_key'] as String;
    final message = _storedByKey.putIfAbsent(
      key,
      () => {
        ..._stored(_nextId++, key, conversationId, to, payload['content'] as String, now),
        'attachments': _attachments(payload),
      },
    );
    if (!onUserTopic) return message;
    return {
      'message': message,
      'conversation': {
        'id': conversationId,
        'first_phone_number': _us,
        'second_phone_number': to,
        'inserted_at': now,
        'updated_at': now,
      },
    };
  }

  /// The core answers the files of a message by the ids it was sent.
  List<Map<String, dynamic>> _attachments(Map<String, dynamic> payload) => [
    for (final (position, id) in ((payload['attachment_ids'] as List?) ?? const []).indexed)
      {
        'id': id,
        'position': position,
        'kind': 'image',
        'status': 'ready',
        'content_type': 'image/jpeg',
        'size': 100,
        'metadata': {'width': 2048, 'height': 1536},
        'thumbnail': {'content_type': 'image/jpeg', 'width': 320, 'height': 240},
      },
  ];

  Map<String, dynamic> _stored(int id, String key, int conversationId, String to, String content, String now) => {
    'id': id,
    'idempotency_key': key,
    'external_id': null,
    'sms_conversation_id': conversationId,
    'from_phone_number': _us,
    'to_phone_number': to,
    'sending_status': 'sent',
    'content': content,
    'inserted_at': now,
    'updated_at': now,
  };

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
const _newConversationId = 9;
const _sentId = 501;
const _us = '+12025550101';
const _them = '+12025550103';
const _stranger = '+12025550104';
const _userTopic = 'chat:user:me';
const _conversationTopic = 'chat:sms:$_conversationId';
const _newEvent = 'sms:message:new';
const _deleteEvent = 'sms:message:delete:$_sentId';
const _cursorEvent = 'sms:conversation:cursor:set';

void main() {
  late AppDatabase db;
  late SmsRepository sms;
  late SmsOutboxRepository outbox;
  late _FakeCore core;
  late PhoenixSocket socket;
  late SmsOutboxWorker worker;
  late List<LogRecord> severe;
  late StreamSubscription<LogRecord> logs;

  Future<void> start(_Answer Function(String event) answerFor, {bool join = true}) async {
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
        sendingStatus: SendingStatus.sent,
        content: 'hello',
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      ),
    );
    core = _FakeCore(answerFor);
    await core.start();
    // A short push timeout stands for a server that does not answer, so a lost
    // answer costs the test a fraction of a second instead of ten.
    socket = PhoenixSocket(core.url, socketOptions: PhoenixSocketOptions(timeout: const Duration(milliseconds: 300)));
    await socket.connect();
    await socket.createUserChannel('me').join().future;
    final conversation = socket.createSmsConversationChannel(_conversationId);
    if (join) await conversation.join().future;
    worker = SmsOutboxWorker(
      socket,
      sms,
      outbox,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    );
  }

  setUp(() {
    // What the worker reports as a fault it also logs as severe; Crashlytics
    // itself records nothing in a debug run, so the log is what a test sees.
    severe = [];
    logs = Logger.root.onRecord
        .where((r) => r.loggerName == 'SmsOutboxWorker' && r.level >= Level.SEVERE)
        .listen(severe.add);
  });

  tearDown(() async {
    await logs.cancel();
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

  SmsOutboxMessageEntry message(String key, {String to = _them, int? conversationId = _conversationId}) =>
      SmsOutboxMessageEntry(
        idKey: key,
        fromPhoneNumber: _us,
        toPhoneNumber: to,
        content: 'hi',
        conversationId: conversationId,
        createdAt: DateTime.now(),
      );

  const delete = SmsOutboxMessageDeleteEntry(id: _sentId, idKey: 'sent-1', conversationId: _conversationId);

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
    await outbox.upsertOutboxMessageDelete(delete);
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
        sendingStatus: SendingStatus.sent,
        content: 'hi',
        createdAt: now,
        updatedAt: now,
        deletedAt: null,
      ),
    );

    expect(await eventually(() async => (await outbox.getOutboxMessages()).isEmpty), isTrue);
  });

  group('a message goes on the topic the core checks it against', () {
    test('the first message to a new number goes on the user topic and stores the conversation', () async {
      await start((_) => _Answer.ok);
      await outbox.upsertOutboxMessage(message('k1', to: _stranger, conversationId: null));
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      final push = core.pushes.single;
      expect(push.topic, _userTopic);
      expect(push.payload['from_phone_number'], _us);
      expect(push.payload['to_phone_number'], _stranger);
      expect((await sms.getConversation(_newConversationId))?.secondPhoneNumber, _stranger);
      expect((await sms.getMessageHistory(_newConversationId)).single.idKey, 'k1');
    });

    test('a reply goes on the conversation topic and is stored in the conversation', () async {
      await start((_) => _Answer.ok);
      await outbox.upsertOutboxMessage(message('k1'));
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      expect(core.pushes.single.topic, _conversationTopic);
      expect((await sms.getMessageHistory(_conversationId)).map((m) => m.idKey), contains('k1'));
    });

    test('a message written to a new number goes on the conversation topic once that conversation is stored', () async {
      await start((_) => _Answer.ok);
      // Written with no conversation, but the two numbers have one by now.
      await outbox.upsertOutboxMessage(message('k1', conversationId: null));
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      expect(core.pushes.single.topic, _conversationTopic);
    });
  });

  test('a delete the server keeps refusing is kept as failed after seven sends and the message stays', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessageDelete(delete);
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessageDeletes()).single.isFailed), isTrue);
    expect(core.count(_deleteEvent), 7);
    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
    expect((await sms.getMessageHistory(_conversationId)).single.deletedAt, isNull);
  });

  test('a delete the server takes marks the message deleted and leaves the outbox', () async {
    await start((_) => _Answer.ok);
    await outbox.upsertOutboxMessageDelete(delete);
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessageDeletes()).isEmpty), isTrue);
    expect(core.pushes.single.topic, _conversationTopic);
    expect((await sms.getMessageById(_sentId))?.deletedAt, isNotNull);
  });

  test('a message the server refuses fails at its first send with the code and is not reported as a fault', () async {
    await start((_) => _Answer.forbidden);
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
    expect(core.count(_newEvent), 1);
    expect((await outbox.getOutboxMessages()).single.failureCode, 'forbidden');
    expect(severe, isEmpty);
  });

  test('a message the server keeps failing is failed without a code after seven sends and reported', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
    expect((await outbox.getOutboxMessages()).single.failureCode, isNull);
    expect(severe.map((r) => r.message), [contains('_processNewMessage.afterAttemptsExceeded')]);
  });

  test('a failed message stays failed for a worker started later, as after a restart of the app', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();
    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);

    worker.dispose();
    worker = SmsOutboxWorker(
      socket,
      sms,
      outbox,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    )..init();

    expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
    expect((await outbox.getOutboxMessages()).single.isFailed, isTrue);
  });

  test(
    'while the conversation is not joined nothing is sent and no attempt is spent; once joined it goes once',
    () async {
      await start((_) => _Answer.ok, join: false);
      await outbox.upsertOutboxMessage(message('k1'));
      await outbox.upsertOutboxMessageDelete(delete);
      await outbox.upsertOutboxReadCursor(
        SmsOutboxReadCursorEntry(conversationId: _conversationId, time: DateTime.now()),
      );
      worker.init();
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final waiting = (await outbox.getOutboxMessages()).single;
      expect(waiting.sendAttempts, 0);
      expect(waiting.isFailed, isFalse);
      expect((await outbox.getOutboxMessageDeletes()).single.sendAttempts, 0);
      expect((await outbox.getOutboxReadCursors()).single.sendAttempts, 0);
      expect(core.pushes, isEmpty);

      await socket.getSmsConversationChannel(_conversationId)!.join().future;

      expect(await eventually(outboxIsEmpty), isTrue);
      expect(core.count(_newEvent), 1);
    },
  );

  test('a send whose answer was lost goes again with the same idempotency key', () async {
    var answered = false;
    await start((event) {
      if (event != _newEvent || answered) return _Answer.ok;
      answered = true;
      return _Answer.silent;
    });
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(core.pushes.map((p) => p.idKey), ['k1', 'k1']);
    expect((await sms.getMessageHistory(_conversationId)).where((m) => m.idKey == 'k1'), hasLength(1));
  });

  test('a send the connection takes away spends no attempt and goes once the connection is back', () async {
    var drops = 0;
    await start((_) => drops++ < 8 ? _Answer.drop : _Answer.ok);
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();

    expect(
      await eventually(() async => (await sms.getMessageHistory(_conversationId)).any((m) => m.idKey == 'k1')),
      isTrue,
    );
    expect(core.count(_newEvent), 9);
    expect(await outbox.getOutboxMessages(), isEmpty);
  });

  group('an entry removed while its send waits for an answer stays removed when the send fails', () {
    test('a message', () async {
      await start((_) {
        // The user discards the message while this send is out.
        unawaited(outbox.deleteOutboxMessage('k1'));
        return _Answer.silent;
      });
      await outbox.upsertOutboxMessage(message('k1'));
      worker.init();

      expect(await eventually(() async => core.count(_newEvent) == 1), isTrue);
      expect(await pushesDuring(const Duration(milliseconds: 700)), 0);
      expect(await outbox.getOutboxMessages(), isEmpty);
    });

    test('a delete', () async {
      await start((_) {
        unawaited(outbox.deleteOutboxMessageDelete(_sentId));
        return _Answer.silent;
      });
      await outbox.upsertOutboxMessageDelete(delete);
      worker.init();

      expect(await eventually(() async => core.count(_deleteEvent) == 1), isTrue);
      expect(await pushesDuring(const Duration(milliseconds: 700)), 0);
      expect(await outbox.getOutboxMessageDeletes(), isEmpty);
    });
  });

  test(
    'a sent message whose conversation went from this device meanwhile goes with it and is not sent again',
    () async {
      await start((_) => _Answer.ok);
      // A sync removes the conversation while the send is out. Its outbox
      // entries go with it, so the answer has neither a conversation to be
      // stored in nor an entry left to count the failed store against.
      core.whileOut = () => sms.deleteConversationById(_conversationId);
      await outbox.upsertOutboxMessage(message('k1'));
      worker.init();

      expect(await eventually(() async => core.count(_newEvent) == 1), isTrue);
      expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
      expect(await outbox.getOutboxMessages(), isEmpty);
      expect(await sms.getConversation(_conversationId), isNull);
      expect(severe, isEmpty);
    },
  );

  test('a sent message whose answer cannot be stored leaves the outbox and is not sent again', () async {
    await start((_) => _Answer.ok);
    final flaky = _FlakySms(appDatabase: db)..failWrites = 1;
    worker = SmsOutboxWorker(
      socket,
      flaky,
      outbox,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    );
    // To a new number, so the entry hangs on no conversation and outlives
    // whatever happens to the store.
    await outbox.upsertOutboxMessage(message('k1', to: _stranger, conversationId: null));
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
    expect(core.count(_newEvent), 1);
    // The core has the message; the store did fail, and the next sync of the
    // conversation brings it.
    expect(await sms.getMessageHistory(_newConversationId), isEmpty);
    expect(severe, isEmpty);
  });

  group('a read cursor', () {
    test('goes on the conversation topic, is stored and leaves the outbox', () async {
      await start((_) => _Answer.ok);
      final readAt = DateTime.utc(2026, 12, 15, 10, 30);
      await outbox.upsertOutboxReadCursor(SmsOutboxReadCursorEntry(conversationId: _conversationId, time: readAt));
      worker.init();

      expect(await eventually(() async => (await outbox.getOutboxReadCursors()).isEmpty), isTrue);
      final push = core.pushes.single;
      expect(push.topic, _conversationTopic);
      expect(push.payload, {'last_read_at': readAt.toIso8601String()});
      final stored = (await sms.watchMessageReadCursors(_conversationId).first).single;
      expect(stored.userId, 'me');
      expect(stored.time.isAtSameMomentAs(readAt), isTrue);
    });

    test('the core keeps failing is dropped after seven sends and reported', () async {
      await start((_) => _Answer.error);
      await outbox.upsertOutboxReadCursor(
        SmsOutboxReadCursorEntry(conversationId: _conversationId, time: DateTime.now()),
      );
      worker.init();

      expect(await eventually(() async => (await outbox.getOutboxReadCursors()).isEmpty), isTrue);
      expect(core.count(_cursorEvent), 7);
      expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
      expect(severe.map((r) => r.message), [contains('_processReadCursor.afterAttemptsExceeded')]);
    });

    test('the core refuses is dropped at its first send and not reported as a fault', () async {
      await start((_) => _Answer.forbidden);
      await outbox.upsertOutboxReadCursor(
        SmsOutboxReadCursorEntry(conversationId: _conversationId, time: DateTime.now()),
      );
      worker.init();

      expect(await eventually(() async => (await outbox.getOutboxReadCursors()).isEmpty), isTrue);
      expect(core.count(_cursorEvent), 1);
      expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
      expect(severe, isEmpty);
    });
  });

  test('a pass that fails is reported and the next pass sends the outbox', () async {
    await start((_) => _Answer.ok);
    final flaky = _FlakyOutbox(appDatabase: db)..failReads = 1;
    worker = SmsOutboxWorker(
      socket,
      sms,
      flaky,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    );
    await outbox.upsertOutboxMessage(message('k1'));
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(severe.map((r) => r.message), [contains('[pass]')]);
    expect(core.count(_newEvent), 1);
  });

  test('a disposed worker sends nothing written after it stopped', () async {
    await start((_) => _Answer.ok);
    worker
      ..init()
      ..dispose();
    // Lets a pass already under way finish over the empty outbox.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await outbox.upsertOutboxMessage(message('k1'));

    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
    expect((await outbox.getOutboxMessages()).single.sendAttempts, 0);
  });

  group('a message with files', () {
    late Directory root;
    late String outboxPath;
    late AttachmentsRepository cache;
    late AttachmentsOutboxRepository files;

    setUp(() {
      root = Directory.systemTemp.createTempSync('sms_outbox_files_test_');
      outboxPath = '${root.path}/outbox';
      cache = attachmentsRepositoryAt('${root.path}/cache');
    });

    tearDown(() {
      cache.dispose();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    /// A message of two pictures as the attachments outbox worker would have
    /// left them, prepared in their folders.
    Future<void> startWithFiles(_Answer Function(String event) answerFor) async {
      await start(answerFor);
      files = attachmentsOutboxRepositoryAt(db, outboxPath, cache);
      worker = SmsOutboxWorker(socket, sms, outbox, files, pause: const Duration(milliseconds: 10));
      final attachments = <OutboxAttachment>[];
      for (final (position, id) in ['f1', 'f2'].indexed) {
        final folder = Directory('$outboxPath/$id')..createSync(recursive: true);
        File('${folder.path}/source.jpg').writeAsBytesSync([1, 2, 3]);
        File('${folder.path}/prepared.jpg').writeAsBytesSync([1, 2]);
        File('${folder.path}/thumbnail.jpg').writeAsBytesSync([1]);
        attachments.add(
          OutboxAttachment(
            id: id,
            position: position,
            kind: AttachmentKind.image,
            sourcePath: '$id/source.jpg',
            preparedPath: '$id/prepared.jpg',
            thumbnailPath: '$id/thumbnail.jpg',
            createdAt: DateTime.now(),
          ),
        );
      }
      await outbox.upsertOutboxMessage(
        SmsOutboxMessageEntry(
          idKey: 'k1',
          fromPhoneNumber: _us,
          toPhoneNumber: _them,
          content: '',
          conversationId: _conversationId,
          createdAt: DateTime.now(),
          attachments: attachments,
        ),
      );
    }

    test('waits, unsent and with no attempt spent, until every file is on the core', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setUploaded('f1', 'core-1');
      worker.init();

      expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
      final waiting = (await outbox.getOutboxMessages()).single;
      expect(waiting.sendAttempts, 0);
      expect(waiting.isFailed, isFalse);
    });

    test(
      'goes as one message with the ids of its files in their order, the sent files kept as the cached ones',
      () async {
        await startWithFiles((_) => _Answer.ok);
        await files.setUploaded('f1', 'core-1');
        await files.setUploaded('f2', 'core-2');
        worker.init();

        expect(await eventually(outboxIsEmpty), isTrue);
        final push = core.pushes.single;
        expect(push.payload['content'], '');
        expect(push.payload['attachment_ids'], ['core-1', 'core-2']);

        final stored = (await sms.getMessageHistory(_conversationId)).firstWhere((m) => m.idKey == 'k1');
        expect(stored.attachments.map((a) => a.id), ['core-1', 'core-2']);
        // The sender downloads nothing of what it has just sent.
        expect(cache.file('core-1')?.readAsBytesSync(), [1, 2]);
        expect(cache.thumbnail('core-2')?.readAsBytesSync(), [1]);
        expect(Directory('$outboxPath/f1').existsSync(), isFalse);
        expect(Directory('$outboxPath/f2').existsSync(), isFalse);
        expect(await files.getFiles(), isEmpty);
      },
    );

    test('a text goes without the key of files, as before attachments', () async {
      await start((_) => _Answer.ok);
      await outbox.upsertOutboxMessage(message('k1'));
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      expect(core.pushes.single.payload.containsKey('attachment_ids'), isFalse);
    });

    test('is given up on, unsent, once a file has failed for good and no step runs on the others', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setFailure('f1', 'not_prepared');
      await files.setStage('f2', OutboxAttachmentStage.uploading, 0.5);
      worker.init();

      // The upload of the other file is still running: it is let finish.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await outbox.getOutboxMessages()).single.isFailed, isFalse);

      await files.setUploaded('f2', 'core-2');

      expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
      expect((await outbox.getOutboxMessages()).single.failureCode, 'attachment_failed');
      expect(core.pushes, isEmpty);
    });

    test('is given up on as too large once a file could not be made to fit, which an Edit puts right', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setUploaded('f1', 'core-1');
      await files.setFailure('f2', OutboxAttachment.tooLargeFailure);
      worker.init();

      expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
      // The word the core has for such a message: the same text, the same Edit.
      expect((await outbox.getOutboxMessages()).single.failureCode, 'mms_media_too_large');
      expect(core.pushes, isEmpty);
    });

    test('sent again by the user, its files go on from their last finished steps', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setUploaded('f2', 'core-2');
      await files.setFailure('f1', 'attempts_spent');
      worker.init();
      expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);

      await outbox.retryOutboxMessage((await outbox.getOutboxMessages()).single);

      final retried = (await outbox.getOutboxMessages()).single;
      expect(retried.isFailed, isFalse);
      expect(retried.attachments.map((f) => f.failure), [null, null]);
      expect(retried.attachments.map((f) => f.attachmentId), [null, 'core-2']);
    });

    test('whose uploads the core no longer has takes them back to be made again', () async {
      await startWithFiles((_) => _Answer.attachmentGone);
      await files.setUploaded('f1', 'core-1');
      await files.setUploaded('f2', 'core-2');
      worker.init();

      expect(await eventually(() async => core.count(_newEvent) == 1), isTrue);
      expect(
        await eventually(() async {
          final entry = (await outbox.getOutboxMessages()).single;
          return entry.attachments.every((f) => f.attachmentId == null);
        }),
        isTrue,
      );
      final entry = (await outbox.getOutboxMessages()).single;
      expect(entry.isFailed, isFalse);
      expect(entry.sendAttempts, 1);
      // It waits for the files again and is not sent without them.
      expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
    });

    test('refused for files too large for one message is failed at its first send, keeping the code', () async {
      await startWithFiles((_) => _Answer.mmsTooLarge);
      await files.setUploaded('f1', 'core-1');
      await files.setUploaded('f2', 'core-2');
      worker.init();

      expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
      final entry = (await outbox.getOutboxMessages()).single;
      expect(entry.failureCode, 'mms_media_too_large');
      expect(core.count(_newEvent), 1);
      // Taking a file off with Edit puts it right: the user may send it again.
      expect(canRetryFailure(entry.failureCode), isTrue);
      expect(severe, isEmpty);
    });
  });
}
