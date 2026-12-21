import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/outbox/chats_outbox_worker.dart';
import 'package:webtrit_phone/features/messaging/services/outbox/messages_outbox_retry_policy.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../attachments_fixtures.dart';

/// How the fake server answers a push.
enum _Answer { ok, error, forbidden, attachmentGone, silent, drop }

/// A Phoenix server (v2 frames) on a local port: it joins every topic and
/// answers every other push as the test says, recording what was pushed. The
/// worker talks to it through a real socket, so what is exercised is the wire
/// the app really uses, not a stub of it.
class _FakeCore {
  _FakeCore(this.answerFor);

  _Answer Function(String event) answerFor;
  final pushes = <({String event, String? idKey, Map<String, dynamic> payload})>[];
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
        pushes.add((
          event: event,
          idKey: payload['idempotency_key'] as String?,
          payload: payload.cast<String, dynamic>(),
        ));
        switch (answerFor(event)) {
          case _Answer.silent:
            return;
          case _Answer.drop:
            // The connection goes away under the push, as on a network drop.
            ws.close();
            return;
          case _Answer.error:
            return reply('error', {'code': 'internal_server_error'});
          case _Answer.forbidden:
            return reply('error', {'code': 'forbidden'});
          case _Answer.attachmentGone:
            return reply('error', {'code': 'attachment_not_found'});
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

/// A store whose writes of messages fail while [failWrites] is above zero.
class _FlakyChats extends ChatsRepository {
  _FlakyChats({required super.appDatabase});

  var failWrites = 0;

  @override
  Future<void> upsertMessage(ChatMessage message, {bool silent = false}) async {
    if (failWrites > 0) {
      failWrites--;
      throw StateError('database is busy');
    }
    return super.upsertMessage(message, silent: silent);
  }
}

/// An outbox whose reads fail while [failReads] is above zero, as a database
/// that is busy or closing would.
class _FlakyOutbox extends ChatsOutboxRepository {
  _FlakyOutbox({required super.appDatabase});

  var failReads = 0;

  @override
  Future<List<ChatOutboxMessageEntry>> getChatOutboxMessages() async {
    if (failReads > 0) {
      failReads--;
      throw StateError('database is busy');
    }
    return super.getChatOutboxMessages();
  }
}

const _chatId = 7;
const _sentId = 501;
const _newEvent = 'message:new';
const _editEvent = 'message:edit:$_sentId';
const _deleteEvent = 'message:delete:$_sentId';
const _cursorEvent = 'chat:cursor:set';
const _pushTimeout = Duration(milliseconds: 200);

/// Long enough for a push with no answer to time out and the worker to pass
/// over the outbox a few more times.
const _pastTimeout = Duration(milliseconds: 400);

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
    // answer costs the test a fraction of a second instead of ten; short
    // reconnect delays do the same for a dropped connection.
    socket = PhoenixSocket(
      core.url,
      socketOptions: PhoenixSocketOptions(
        timeout: _pushTimeout,
        reconnectDelays: const [Duration.zero, Duration(milliseconds: 20)],
      ),
    );
    await socket.connect();
    final channel = socket.createChatChannel(_chatId);
    if (join) await channel.join().future;
    worker = ChatsOutboxWorker(
      socket,
      chats,
      outbox,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    );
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
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return condition();
  }

  /// No send in [period]: the worker leaves the outbox alone.
  Future<int> pushesDuring(Duration period) async {
    final before = core.pushes.length;
    await Future<void>.delayed(period);
    return core.pushes.length - before;
  }

  // Each kind is wired to its own retry and give-up path, so each is sent.
  for (final (kind, event, put, isFailed, intact)
      in <(String, String, Future<void> Function(), Future<bool> Function(), Future<void> Function())>[
        (
          'a message is kept as failed and keeps its text',
          _newEvent,
          () =>
              outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId)),
          () async => (await outbox.getChatOutboxMessages()).single.isFailed,
          () async => expect((await outbox.getChatOutboxMessages()).single.content, 'hello'),
        ),
        (
          'an edit is kept as failed and the message keeps its text',
          _editEvent,
          () => outbox.upsertOutboxMessageEdit(
            const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'new text'),
          ),
          () async => (await outbox.getChatOutboxMessageEdits()).single.isFailed,
          () async => expect((await chats.getMessageById(_sentId))?.content, 'original text'),
        ),
        (
          'a delete is kept as failed and the message stays',
          _deleteEvent,
          () => outbox.upsertOutboxMessageDelete(
            const ChatOutboxMessageDeleteEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId),
          ),
          () async => (await outbox.getChatOutboxMessageDeletes()).single.isFailed,
          () async => expect((await chats.getMessageById(_sentId))?.deletedAt, isNull),
        ),
      ]) {
    test('a send the server refuses every time: $kind after seven sends, and is not sent again', () async {
      await start((_) => _Answer.error);
      await put();
      worker.init();

      expect(await eventually(isFailed), isTrue);
      // The failed guard holds on every later pass, as for a worker started
      // after a restart of the app: it reads the same row.
      expect(await pushesDuring(const Duration(milliseconds: 100)), 0);
      expect(core.count(event), 7);
      await intact();
    });
  }

  test('a failed message sent again by the user goes with the same idempotency key and is stored once', () async {
    var answer = _Answer.error;
    await start((_) => answer);
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();
    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).single.isFailed), isTrue);

    answer = _Answer.ok;
    await outbox.upsertOutboxMessage((await outbox.getChatOutboxMessages()).single.retry());

    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
    expect(core.pushes.map((p) => p.idKey).toSet(), {'k1'});
    expect((await chats.getMessageHistory(_chatId)).where((m) => m.idKey == 'k1'), hasLength(1));
  });

  test('a failed edit sent again by the user is applied', () async {
    var answer = _Answer.error;
    await start((_) => answer);
    await outbox.upsertOutboxMessageEdit(
      const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'new text'),
    );
    worker.init();
    expect(await eventually(() async => (await outbox.getChatOutboxMessageEdits()).single.isFailed), isTrue);

    answer = _Answer.ok;
    await outbox.upsertOutboxMessageEdit((await outbox.getChatOutboxMessageEdits()).single.retry());

    expect(await eventually(() async => (await outbox.getChatOutboxMessageEdits()).isEmpty), isTrue);
    expect((await chats.getMessageById(_sentId))?.content, 'new text');
  });

  test('a failed message the server turns out to have stored is dropped when that message arrives', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();
    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).single.isFailed), isTrue);

    final now = DateTime.now();
    await chats.upsertMessage(
      ChatMessage(
        id: 1001,
        idKey: 'k1',
        senderId: 'me',
        chatId: _chatId,
        replyToId: null,
        forwardFromId: null,
        authorId: null,
        content: 'hello',
        createdAt: now,
        updatedAt: now,
        editedAt: null,
        deletedAt: null,
      ),
    );

    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
  });

  /// The message of the chat as the server has it after a change the app
  /// never heard the answer to.
  ChatMessage stored({required String content, DateTime? deletedAt}) {
    final now = DateTime.now();
    return ChatMessage(
      id: _sentId,
      idKey: 'sent-1',
      senderId: 'me',
      chatId: _chatId,
      replyToId: null,
      forwardFromId: null,
      authorId: null,
      content: content,
      createdAt: now,
      updatedAt: now,
      editedAt: deletedAt == null ? now : null,
      deletedAt: deletedAt,
    );
  }

  test('a failed edit the server turns out to have made is dropped when the edited message arrives', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessageEdit(
      const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'new text'),
    );
    worker.init();
    expect(await eventually(() async => (await outbox.getChatOutboxMessageEdits()).single.isFailed), isTrue);

    // Another change of the message, not this edit: the failed one stays.
    await chats.upsertMessage(stored(content: 'other text'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await outbox.getChatOutboxMessageEdits()).single.isFailed, isTrue);

    await chats.upsertMessage(stored(content: 'new text'));
    expect(await eventually(() async => (await outbox.getChatOutboxMessageEdits()).isEmpty), isTrue);
  });

  test('a failed delete the server turns out to have made is dropped when the deleted message arrives', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxMessageDelete(
      const ChatOutboxMessageDeleteEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId),
    );
    worker.init();
    expect(await eventually(() async => (await outbox.getChatOutboxMessageDeletes()).single.isFailed), isTrue);

    await chats.upsertMessage(stored(content: 'original text', deletedAt: DateTime.now()));
    expect(await eventually(() async => (await outbox.getChatOutboxMessageDeletes()).isEmpty), isTrue);
  });

  test('while the chat is not joined nothing is sent and no attempt is spent; once joined it goes once', () async {
    await start((_) => _Answer.ok, join: false);
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    final waiting = (await outbox.getChatOutboxMessages()).single;
    expect(waiting.sendAttempts, 0);
    expect(waiting.isFailed, isFalse);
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
  for (final (kind, event, remove, put, entries)
      in <(String, String, Future<void> Function(), Future<void> Function(), Future<List<Object>> Function())>[
        (
          'a message',
          _newEvent,
          // The user discards the message while this send is out.
          () => outbox.deleteOutboxMessage('k1'),
          () =>
              outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId)),
          () => outbox.getChatOutboxMessages(),
        ),
        (
          'an edit',
          _editEvent,
          () => outbox.deleteOutboxMessageEdit(_sentId),
          () => outbox.upsertOutboxMessageEdit(
            const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'new text'),
          ),
          () => outbox.getChatOutboxMessageEdits(),
        ),
        (
          'a delete',
          _deleteEvent,
          () => outbox.deleteOutboxMessageDelete(_sentId),
          () => outbox.upsertOutboxMessageDelete(
            const ChatOutboxMessageDeleteEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId),
          ),
          () => outbox.getChatOutboxMessageDeletes(),
        ),
      ]) {
    test('$kind removed while its send waits for an answer stays removed when the send fails', () async {
      await start((_) {
        unawaited(remove());
        return _Answer.silent;
      });
      await put();
      worker.init();

      expect(await eventually(() async => core.count(event) == 1), isTrue);
      // Past the push timeout and a few passes of the worker.
      expect(await pushesDuring(_pastTimeout), 0);
      expect(await entries(), isEmpty);
    });
  }

  test('a failure of the edit sent first leaves a later edit of the message to be sent', () async {
    var first = true;
    await start((_) {
      if (!first) return _Answer.ok;
      first = false;
      // The user edits the message again while the first edit is out.
      unawaited(
        outbox.upsertOutboxMessageEdit(
          const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'newer text'),
        ),
      );
      return _Answer.forbidden;
    });
    await outbox.upsertOutboxMessageEdit(
      const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'new text'),
    );
    worker.init();

    expect(await eventually(() async => (await outbox.getChatOutboxMessageEdits()).isEmpty), isTrue);
    expect(core.count(_editEvent), 2);
    expect((await chats.getMessageById(_sentId))?.content, 'newer text');
  });

  test('a sent message whose answer cannot be stored leaves the outbox and is not sent again', () async {
    await start((_) => _Answer.ok);
    final flaky = _FlakyChats(appDatabase: db)..failWrites = 1;
    worker = ChatsOutboxWorker(
      socket,
      flaky,
      outbox,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    );
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();

    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
    expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
    expect(core.count(_newEvent), 1);
    // The core has the message; the store did fail, and the next sync of the
    // chat brings it.
    expect((await chats.getMessageHistory(_chatId)).where((m) => m.idKey == 'k1'), isEmpty);
  });

  test('a read cursor the core keeps failing is dropped after seven sends', () async {
    await start((_) => _Answer.error);
    await outbox.upsertOutboxReadCursor(ChatOutboxReadCursorEntry(chatId: _chatId, time: DateTime.now()));
    worker.init();

    expect(await eventually(() async => (await outbox.getOutboxReadCursors()).isEmpty), isTrue);
    expect(core.count(_cursorEvent), 7);
    expect(await pushesDuring(const Duration(milliseconds: 100)), 0);
  });

  test('a pass that fails leaves the next pass to send the outbox', () async {
    await start((_) => _Answer.ok);
    final flaky = _FlakyOutbox(appDatabase: db)..failReads = 1;
    worker = ChatsOutboxWorker(
      socket,
      chats,
      flaky,
      attachmentsOutboxRepositoryWithoutFiles(db),
      pause: const Duration(milliseconds: 10),
    );
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();

    expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
    expect(core.count(_newEvent), 1);
  });

  group('a message with files', () {
    late Directory root;
    late String outboxPath;
    late AttachmentsRepository cache;
    late AttachmentsOutboxRepository files;

    setUp(() {
      root = Directory.systemTemp.createTempSync('chats_outbox_files_test_');
      outboxPath = '${root.path}/outbox';
      cache = attachmentsRepositoryAt('${root.path}/cache');
    });

    tearDown(() {
      cache.dispose();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    /// A message of two pictures as the attachments outbox worker would have left them,
    /// prepared in their folders.
    Future<void> startWithFiles(_Answer Function(String event) answerFor) async {
      await start(answerFor);
      files = attachmentsOutboxRepositoryAt(db, outboxPath, cache);
      worker = ChatsOutboxWorker(socket, chats, outbox, files, pause: const Duration(milliseconds: 10));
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
        ChatOutboxMessageEntry(idKey: 'k1', content: '', chatId: _chatId, attachments: attachments),
      );
    }

    test('waits, unsent and with no attempt spent, until every file is on the core', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setUploaded('f1', 'core-1');
      worker.init();

      expect(await pushesDuring(const Duration(milliseconds: 300)), 0);
      final waiting = (await outbox.getChatOutboxMessages()).single;
      expect(waiting.sendAttempts, 0);
      expect(waiting.isFailed, isFalse);
    });

    test('goes with the ids of its files in their order, and the sent files become the cached attachments', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setUploaded('f1', 'core-1');
      await files.setUploaded('f2', 'core-2');
      worker.init();

      expect(await eventually(() async => (await outbox.getChatOutboxMessages()).isEmpty), isTrue);
      final push = core.pushes.single;
      expect(push.payload['content'], '');
      expect(push.payload['attachment_ids'], ['core-1', 'core-2']);

      final stored = (await chats.getMessageHistory(_chatId)).firstWhere((m) => m.idKey == 'k1');
      expect(stored.attachments.map((a) => a.id), ['core-1', 'core-2']);
      // The sender downloads nothing of what it has just sent.
      expect(cache.file('core-1')?.readAsBytesSync(), [1, 2]);
      expect(cache.thumbnail('core-2')?.readAsBytesSync(), [1]);
      expect(Directory('$outboxPath/f1').existsSync(), isFalse);
      expect(Directory('$outboxPath/f2').existsSync(), isFalse);
      expect(await files.getFiles(), isEmpty);
    });

    test('is given up on, unsent, once a file has failed for good and no step runs on the others', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setFailure('f1', 'not_prepared');
      await files.setStage('f2', OutboxAttachmentStage.uploading, 0.5);
      worker.init();

      // The upload of the other file is still running: it is let finish.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await outbox.getChatOutboxMessages()).single.isFailed, isFalse);

      await files.setUploaded('f2', 'core-2');

      expect(await eventually(() async => (await outbox.getChatOutboxMessages()).single.isFailed), isTrue);
      expect((await outbox.getChatOutboxMessages()).single.failureCode, 'attachment_failed');
      expect(core.pushes, isEmpty);
    });

    test('is given up on with a reason of its own when the core took no more uploads for now', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setFailure('f1', 'pending_uploads_too_large');
      await files.setUploaded('f2', 'core-2');
      worker.init();

      expect(await eventually(() async => (await outbox.getChatOutboxMessages()).single.isFailed), isTrue);
      expect((await outbox.getChatOutboxMessages()).single.failureCode, 'pending_uploads_too_large');
      expect(core.pushes, isEmpty);
    });

    test('sent again by the user, its files go on from their last finished steps', () async {
      await startWithFiles((_) => _Answer.ok);
      await files.setUploaded('f2', 'core-2');
      await files.setFailure('f1', 'attempts_spent');
      worker.init();
      expect(await eventually(() async => (await outbox.getChatOutboxMessages()).single.isFailed), isTrue);

      await outbox.retryOutboxMessage((await outbox.getChatOutboxMessages()).single);

      final retried = (await outbox.getChatOutboxMessages()).single;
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
          final entry = (await outbox.getChatOutboxMessages()).single;
          return entry.attachments.every((f) => f.attachmentId == null);
        }),
        isTrue,
      );
      final entry = (await outbox.getChatOutboxMessages()).single;
      expect(entry.isFailed, isFalse);
      expect(entry.sendAttempts, 1);
      // It waits for the files again and is not sent without them.
      expect(await pushesDuring(const Duration(milliseconds: 200)), 0);
    });

    test('that only passes on files the core no longer gives is kept as failed at once', () async {
      await startWithFiles((_) => _Answer.attachmentGone);
      // A message passed on: its rows name attachments of another message and have no file of their own.
      await outbox.deleteOutboxMessage('k1');
      await outbox.upsertOutboxMessage(
        ChatOutboxMessageEntry(
          idKey: 'k2',
          content: '',
          chatId: _chatId,
          forwardFromId: 3,
          attachments: [
            OutboxAttachment(
              id: 'fw1',
              position: 0,
              kind: AttachmentKind.image,
              attachmentId: 'core-9',
              createdAt: DateTime.now(),
            ),
          ],
        ),
      );
      worker.init();

      expect(await eventually(() async => (await outbox.getChatOutboxMessages()).single.isFailed), isTrue);
      final entry = (await outbox.getChatOutboxMessages()).single;
      expect((entry.failureCode, entry.attachments.single.attachmentId), ('attachment_not_found', 'core-9'));
      expect(core.count(_newEvent), 1);
      expect(canRetryFailure(entry.failureCode), isFalse);
    });
  });

  test('a send the connection takes away spends no attempt and goes once the connection is back', () async {
    var drops = 0;
    await start((_) => drops++ < 2 ? _Answer.drop : _Answer.ok);
    // With a single send in all, any drop counted as an attempt would leave the
    // entry failed. Each reconnect of the socket costs up to a second of its own
    // jitter, so few drops keep the test short.
    worker = ChatsOutboxWorker(
      socket,
      chats,
      outbox,
      attachmentsOutboxRepositoryWithoutFiles(db),
      retryPolicy: const MessagesOutboxRetryPolicy(limit: 1),
      pause: const Duration(milliseconds: 10),
    );
    await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
    worker.init();

    expect(await eventually(() async => (await chats.getMessageHistory(_chatId)).any((m) => m.idKey == 'k1')), isTrue);
    expect(core.count(_newEvent), 3);
    expect(await outbox.getChatOutboxMessages(), isEmpty);
  });

  group('a stored copy that arrives while the send waits for its answer settles the entry for good', () {
    test('a message whose last send gets no answer', () async {
      final now = DateTime.now();
      await start((_) {
        if (core.count(_newEvent) < 7) return _Answer.error;
        unawaited(
          chats.upsertMessage(
            ChatMessage(
              id: 1001,
              idKey: 'k1',
              senderId: 'me',
              chatId: _chatId,
              replyToId: null,
              forwardFromId: null,
              authorId: null,
              content: 'hello',
              createdAt: now,
              updatedAt: now,
              editedAt: null,
              deletedAt: null,
            ),
          ),
        );
        return _Answer.silent;
      });
      await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: _chatId));
      worker.init();

      expect(await eventually(() async => core.count(_newEvent) == 7), isTrue);
      await Future<void>.delayed(_pastTimeout);
      expect(await outbox.getChatOutboxMessages(), isEmpty);
    });

    test('an edit whose send is refused after the server made it', () async {
      await start((_) {
        unawaited(chats.upsertMessage(stored(content: 'new text')));
        return _Answer.forbidden;
      });
      await outbox.upsertOutboxMessageEdit(
        const ChatOutboxMessageEditEntry(id: _sentId, idKey: 'sent-1', chatId: _chatId, newContent: 'new text'),
      );
      worker.init();

      expect(await eventually(() async => core.count(_editEvent) == 1), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await outbox.getChatOutboxMessageEdits(), isEmpty);
    });
  });
}
