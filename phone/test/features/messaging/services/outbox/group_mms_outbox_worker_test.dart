import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/outbox/group_mms_outbox_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../attachments_fixtures.dart';

/// How the fake server answers a push.
enum _Answer { ok, error, tollFree, notFound, attachmentGone, silent, drop }

/// A Phoenix server (v2 frames) on a local port that joins every topic and
/// answers every other push as the test says, as in the chat and SMS outbox
/// tests: the worker talks to it through a real socket, so the topic a send
/// goes on and its payload are what the app really puts on the wire.
class _FakeCore {
  _FakeCore(this.answerFor);

  _Answer Function(String event) answerFor;

  /// Awaited before a push is answered: what happens on the device while a
  /// send is out.
  Future<void> Function()? whileOut;

  final pushes = <({String topic, String event, Map<String, dynamic> payload})>[];
  final _storedByKey = <String, Map<String, dynamic>>{};

  /// The core keeps one group per set of numbers: a first message to a set it
  /// already has finds that group rather than making another.
  final _groupIds = {
    GroupMmsConversation.numbersKey(const [_us, _a, _b]): _groupId,
  };
  var _nextGroupId = _newGroupId;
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
        pushes.add((topic: topic, event: event, payload: payload.cast<String, dynamic>()));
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
          case _Answer.tollFree:
            return reply('error', {'code': 'group_mms_toll_free'});
          case _Answer.notFound:
            return reply('error', {'code': 'group_mms_conversation_not_found'});
          case _Answer.attachmentGone:
            return reply('error', {'code': 'attachment_not_found'});
          case _Answer.ok:
            return reply('ok', _answer(topic, event, payload.cast<String, dynamic>()));
        }
      });
    });
  }

  Map<String, dynamic> _answer(String topic, String event, Map<String, dynamic> payload) {
    final now = DateTime.now().toUtc().toIso8601String();
    if (event == _cursorEvent) {
      return {
        'group_mms_conversation_id': int.parse(topic.split(':').last),
        'tenant_id': 'tenant',
        'user_id': 'me',
        'last_read_at': payload['last_read_at'],
      };
    }

    // On the user topic the core finds or makes the group of the numbers and
    // answers with it; on a group's topic the message alone.
    final numbers = [payload['from_phone_number'] as String, ...(payload['to_phone_numbers'] as List).cast<String>()];
    final onUserTopic = topic == _userTopic;
    final groupId = onUserTopic
        ? _groupIds.putIfAbsent(GroupMmsConversation.numbersKey(numbers), () => _nextGroupId++)
        : int.parse(topic.split(':').last);
    // A repeated idempotency key is answered with the message already stored,
    // the way the real server does.
    final key = payload['idempotency_key'] as String;
    final message = _storedByKey.putIfAbsent(
      key,
      () => {
        'id': _nextId++,
        'idempotency_key': key,
        'external_id': null,
        'group_mms_conversation_id': groupId,
        'from_phone_number': payload['from_phone_number'],
        'sending_status': 'sent',
        'content': payload['content'],
        'inserted_at': now,
        'updated_at': now,
        // The core answers the files of the message by the ids it was sent.
        'attachments': [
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
        ],
      },
    );
    if (!onUserTopic) return message;
    return {
      'message': message,
      'conversation': {
        'id': groupId,
        'phone_numbers': numbers,
        'read_only': false,
        'inserted_at': now,
        'updated_at': now,
      },
    };
  }

  Future<void> stop() => _server.close(force: true);
}

/// An outbox whose reads fail while [failReads] is above zero, as a database
/// that is busy or closing would.
class _FlakyOutbox extends GroupMmsOutboxRepository {
  _FlakyOutbox({required super.appDatabase});

  var failReads = 0;

  @override
  Future<List<GroupMmsOutboxMessageEntry>> getOutboxMessages() async {
    if (failReads > 0) {
      failReads--;
      throw StateError('database is busy');
    }
    return super.getOutboxMessages();
  }
}

const _groupId = 7;
const _newGroupId = 9;
const _us = '+12025550101';
const _a = '+12025550102';
const _b = '+12025550103';
const _c = '+12025550104';
const _userTopic = 'chat:user:me';
const _groupTopic = 'chat:group_mms:$_groupId';
const _newEvent = 'group_mms:message:new';
const _cursorEvent = 'group_mms:conversation:cursor:set';

void main() {
  late AppDatabase db;
  late GroupMmsRepository groups;
  late GroupMmsOutboxRepository outbox;
  late _FakeCore core;
  late PhoenixSocket socket;
  late GroupMmsOutboxWorker worker;
  late List<LogRecord> severe;
  late StreamSubscription<LogRecord> logs;

  Future<void> start(_Answer Function(String event) answerFor, {bool joinGroup = true}) async {
    db = AppDatabase(NativeDatabase.memory());
    groups = GroupMmsRepository(appDatabase: db);
    outbox = GroupMmsOutboxRepository(appDatabase: db);
    final now = DateTime.now();
    await groups.upsertConversation(
      GroupMmsConversation(
        id: _groupId,
        phoneNumbers: const [_us, _a, _b],
        readOnly: false,
        createdAt: now,
        updatedAt: now,
      ),
    );
    core = _FakeCore(answerFor);
    await core.start();
    // A short push timeout stands for a server that does not answer, so a lost
    // answer costs the test a fraction of a second instead of ten.
    socket = PhoenixSocket(core.url, socketOptions: PhoenixSocketOptions(timeout: const Duration(milliseconds: 300)));
    await socket.connect();
    await socket.createUserChannel('me').join().future;
    final group = socket.createGroupMmsChannel(_groupId);
    if (joinGroup) await group.join().future;
    worker = GroupMmsOutboxWorker(
      socket,
      groups,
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
        .where((r) => r.loggerName == 'GroupMmsOutboxWorker' && r.level >= Level.SEVERE)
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

  /// No send in [period]: the worker leaves the outbox alone.
  Future<int> pushesDuring(Duration period) async {
    final before = core.pushes.length;
    await Future<void>.delayed(period);
    return core.pushes.length - before;
  }

  Future<bool> outboxIsEmpty() async => (await outbox.getOutboxMessages()).isEmpty;

  GroupMmsOutboxMessageEntry message(String key, {List<String> to = const [_a, _b], int? conversationId}) =>
      GroupMmsOutboxMessageEntry(
        idKey: key,
        fromPhoneNumber: _us,
        toPhoneNumbers: to,
        content: 'hi all',
        conversationId: conversationId,
        createdAt: DateTime.now(),
      );

  group('a message goes on the topic the core checks it against', () {
    test('the first message to a new set of numbers goes on the user topic with them and stores the group', () async {
      await start((_) => _Answer.ok);
      await outbox.upsertOutboxMessage(message('k1', to: const [_a, _c]));
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      final push = core.pushes.single;
      expect(push.topic, _userTopic);
      expect(push.payload, {
        'from_phone_number': _us,
        'to_phone_numbers': [_a, _c],
        'content': 'hi all',
        'idempotency_key': 'k1',
      });
      final made = await groups.findConversationByPhoneNumbers(const [_us, _a, _c]);
      expect(made?.id, _newGroupId);
      expect((await groups.getMessageHistory(_newGroupId)).single.idKey, 'k1');
    });

    test('a reply goes on the group topic and is stored in the group', () async {
      await start((_) => _Answer.ok);
      await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      expect(core.pushes.single.topic, _groupTopic);
      expect((await groups.getMessageHistory(_groupId)).single.idKey, 'k1');
    });

    test('a message written to a new set goes on the group topic once the group of its numbers is stored', () async {
      // As for a second message written offline to a new set: by the time it
      // goes, the first one has made the group and it is stored.
      await start((_) => _Answer.ok);
      await outbox.upsertOutboxMessage(message('k1', to: const [_b, _a]));
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      expect(core.pushes.single.topic, _groupTopic);
      expect((await groups.getMessageHistory(_groupId)).single.idKey, 'k1');
    });

    test('a reply whose group was removed from this device keeps its text and is sent by its numbers', () async {
      await start((_) => _Answer.ok);
      await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
      // A sync dropped the group, as after a delete on another device; its
      // channel is still joined, which must not matter.
      await groups.deleteConversationById(_groupId);
      worker.init();

      expect(await eventually(outboxIsEmpty), isTrue);
      final push = core.pushes.single;
      expect(push.topic, _userTopic);
      expect(push.payload['to_phone_numbers'], [_a, _b]);
      expect(push.payload['content'], 'hi all');
      // The core found the same group again and the device has it back.
      expect((await groups.getMessageHistory(_groupId)).single.idKey, 'k1');
    });
  });

  test('while the group topic is not joined nothing of the group is sent and no attempt is spent', () async {
    await start((_) => _Answer.ok, joinGroup: false);
    final readAt = DateTime.now();
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    await outbox.upsertOutboxReadCursor(GroupMmsOutboxReadCursorEntry(conversationId: _groupId, time: readAt));
    worker.init();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final waiting = (await outbox.getOutboxMessages()).single;
    expect(waiting.sendAttempts, 0);
    expect(waiting.isFailed, isFalse);
    expect((await outbox.getOutboxReadCursors()).single.sendAttempts, 0);
    expect(core.pushes, isEmpty);

    await socket.getGroupMmsChannel(_groupId)!.join().future;

    expect(
      await eventually(() async => await outboxIsEmpty() && (await outbox.getOutboxReadCursors()).isEmpty),
      isTrue,
    );
    expect(core.count(_newEvent), 1);
    expect(core.count(_cursorEvent), 1);
  });

  test('a message the core refuses fails at its first send with the code and is not reported as a fault', () async {
    await start((_) => _Answer.tollFree);
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
    final failed = (await outbox.getOutboxMessages()).single;
    expect(failed.failureCode, 'group_mms_toll_free');
    expect(failed.sendAttempts, 1);
    expect(core.count(_newEvent), 1);
    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
    expect(severe, isEmpty);
  });

  test('a server error is sent again with the same key on a later pass and the message is stored once', () async {
    await start((_) => core.count(_newEvent) <= 2 ? _Answer.error : _Answer.ok);
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(core.pushes.map((p) => p.payload['idempotency_key']), ['k1', 'k1', 'k1']);
    expect((await groups.getMessageHistory(_groupId)).where((m) => m.idKey == 'k1'), hasLength(1));
    expect(severe, isEmpty);
  });

  test('a message the server keeps failing is failed without a code after seven sends and reported', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
    final failed = (await outbox.getOutboxMessages()).single;
    expect(failed.failureCode, isNull);
    expect(failed.sendAttempts, 7);
    expect(core.count(_newEvent), 7);
    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
    expect(severe.map((r) => r.message), [contains('_processNewMessage.afterAttemptsExceeded')]);
  });

  test('a send the connection takes away spends no attempt and goes once the connection is back', () async {
    var drops = 0;
    await start((event) => event == _newEvent && drops++ < 8 ? _Answer.drop : _Answer.ok);
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    // More drops than attempts: had any of them been counted, the message
    // would have failed instead.
    expect(core.count(_newEvent), 9);
    expect((await groups.getMessageHistory(_groupId)).single.idKey, 'k1');
  });

  test('a failed message is left alone, and sent again by the user goes with the same key and is stored', () async {
    var refuse = true;
    await start((_) => refuse ? _Answer.tollFree : _Answer.ok);
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    worker.init();
    expect(await eventually(() async => (await outbox.getOutboxMessages()).single.isFailed), isTrue);
    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);

    refuse = false;
    await outbox.retryOutboxMessage((await outbox.getOutboxMessages()).single);

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(core.pushes.map((p) => p.payload['idempotency_key']).toSet(), {'k1'});
    expect((await groups.getMessageHistory(_groupId)).single.idKey, 'k1');
  });

  test('a sent message whose group went from this device meanwhile leaves the outbox and is not sent again', () async {
    await start((_) => _Answer.ok);
    // A sync removes the group while the send is out, so the answer has no
    // group to be stored in; the next sync of the group brings the message.
    core.whileOut = () => groups.deleteConversationById(_groupId);
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    worker.init();

    expect(await eventually(outboxIsEmpty), isTrue);
    expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
    expect(core.count(_newEvent), 1);
    expect(await groups.getConversation(_groupId), isNull);
    // Not stored: the store did fail, so the outbox entry went on the path
    // that settles it anyway rather than on the path of a stored message.
    expect(await groups.getMessageHistory(_groupId), isEmpty);
    expect(severe, isEmpty);
  });

  test('a message discarded while its send is out stays discarded when the send fails', () async {
    await start((_) {
      unawaited(outbox.deleteOutboxMessage('k1'));
      return _Answer.silent;
    });
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
    worker.init();

    expect(await eventually(() async => core.count(_newEvent) == 1), isTrue);
    expect(await pushesDuring(const Duration(milliseconds: 700)), 0);
    expect(await outbox.getOutboxMessages(), isEmpty);
  });

  group('a read cursor', () {
    test('goes on the group topic, is stored as the core answers it and leaves the outbox', () async {
      await start((_) => _Answer.ok);
      final readAt = DateTime.utc(2026, 12, 15, 10, 30);
      await outbox.upsertOutboxReadCursor(GroupMmsOutboxReadCursorEntry(conversationId: _groupId, time: readAt));
      worker.init();

      expect(await eventually(() async => (await outbox.getOutboxReadCursors()).isEmpty), isTrue);
      final push = core.pushes.single;
      expect(push.topic, _groupTopic);
      expect(push.payload, {'last_read_at': readAt.toIso8601String()});
      final stored = (await groups.watchMessageReadCursors(_groupId).first).single;
      expect(stored.userId, 'me');
      expect(stored.time.isAtSameMomentAs(readAt), isTrue);
    });

    test('the core keeps failing is dropped after seven sends and reported', () async {
      await start((_) => _Answer.error);
      await outbox.upsertOutboxReadCursor(
        GroupMmsOutboxReadCursorEntry(conversationId: _groupId, time: DateTime.now()),
      );
      worker.init();

      expect(await eventually(() async => (await outbox.getOutboxReadCursors()).isEmpty), isTrue);
      expect(core.count(_cursorEvent), 7);
      expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
      expect(severe.map((r) => r.message), [contains('_processReadCursor.afterAttemptsExceeded')]);
    });

    test('the core refuses is dropped at its first send and not reported as a fault', () async {
      await start((_) => _Answer.notFound);
      await outbox.upsertOutboxReadCursor(
        GroupMmsOutboxReadCursorEntry(conversationId: _groupId, time: DateTime.now()),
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
    worker = GroupMmsOutboxWorker(
      socket,
      groups,
      flaky,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    );
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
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
    await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));

    expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
    expect((await outbox.getOutboxMessages()).single.sendAttempts, 0);
  });

  group('a message with files', () {
    late Directory root;
    late String outboxPath;
    late AttachmentsRepository cache;
    late AttachmentsOutboxRepository files;

    setUp(() {
      root = Directory.systemTemp.createTempSync('group_mms_outbox_files_test_');
      outboxPath = '${root.path}/outbox';
      cache = attachmentsRepositoryAt('${root.path}/cache');
    });

    tearDown(() {
      cache.dispose();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    /// A reply of two pictures to the stored group, as the attachments outbox
    /// worker would have left them, prepared in their folders.
    Future<void> startWithFiles(_Answer Function(String event) answerFor) async {
      await start(answerFor);
      files = attachmentsOutboxRepositoryAt(db, outboxPath, cache);
      worker = GroupMmsOutboxWorker(socket, groups, outbox, files, pause: const Duration(milliseconds: 10));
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
        GroupMmsOutboxMessageEntry(
          idKey: 'k1',
          fromPhoneNumber: _us,
          toPhoneNumbers: const [_a, _b],
          content: '',
          conversationId: _groupId,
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
        expect(push.topic, _groupTopic);
        expect(push.payload['content'], '');
        expect(push.payload['attachment_ids'], ['core-1', 'core-2']);

        final stored = (await groups.getMessageHistory(_groupId)).firstWhere((m) => m.idKey == 'k1');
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
      await outbox.upsertOutboxMessage(message('k1', conversationId: _groupId));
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
  });
}
