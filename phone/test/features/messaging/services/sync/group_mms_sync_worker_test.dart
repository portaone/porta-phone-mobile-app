import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/features/messaging/services/sync/group_mms_sync_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// A Phoenix server (v2 frames) on a local port that plays the core's group
/// MMS topics, as in the SMS outbox test: the worker reads its socket through
/// the channel extensions, which are not mockable, so it talks to this server
/// through a real socket and stores into a real in-memory database.
class _FakeCore {
  /// What `group_mms:conversation:get_all` answers on the user topic.
  List<int> userGroupIds = [];

  /// What `group_mms:conversation:get` answers, by group.
  final groups = <int, Map<String, dynamic>>{};

  /// Every message the core holds, by group; history and updates page these.
  final messages = <int, List<Map<String, dynamic>>>{};

  /// What `group_mms:conversation:cursor:get` answers, by group.
  final cursors = <int, List<Map<String, dynamic>>>{};

  /// Whether to answer a push with an error instead.
  bool Function(String topic, String event) refuse = (_, _) => false;

  final pushes = <({String topic, String event, Map<String, dynamic> payload})>[];
  final _sockets = <WebSocket>[];
  late final HttpServer _server;

  String get url => 'ws://127.0.0.1:${_server.port}/messaging/v1/websocket';

  int count(String topic, String event) => pushes.where((p) => p.topic == topic && p.event == event).length;

  Iterable<Map<String, dynamic>> payloads(String topic, String event) =>
      pushes.where((p) => p.topic == topic && p.event == event).map((p) => p.payload);

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final ws = await WebSocketTransformer.upgrade(request);
      _sockets.add(ws);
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
        if (event == 'heartbeat') return reply('ok', {});
        pushes.add((topic: topic, event: event, payload: payload.cast<String, dynamic>()));
        if (event == 'phx_join' || event == 'phx_leave') return reply('ok', {});
        if (refuse(topic, event)) return reply('error', {'code': 'internal_server_error'});
        reply('ok', _answer(topic, event, payload.cast<String, dynamic>()));
      });
    });
  }

  Object _answer(String topic, String event, Map<String, dynamic> payload) {
    final groupId = int.tryParse(topic.split(':').last) ?? -1;
    final held = [...?messages[groupId]];
    switch (event) {
      case 'group_mms:conversation:get_all':
        return userGroupIds;
      case 'group_mms:conversation:get':
        return groups[groupId]!;
      case 'group_mms:conversation:cursor:get':
        return cursors[groupId] ?? [];
      case 'group_mms:message:history':
        final before = payload['created_before'] as String?;
        final page =
            held.where((m) => before == null || _time(m, 'inserted_at').isBefore(DateTime.parse(before))).toList()
              ..sort((a, b) => _time(b, 'inserted_at').compareTo(_time(a, 'inserted_at')));
        return {'data': page.take(payload['limit'] as int).toList()};
      case 'group_mms:message:updates':
        final after = DateTime.parse(payload['updated_after'] as String);
        final page = held.where((m) => _time(m, 'updated_at').isAfter(after)).toList()
          ..sort((a, b) => _time(a, 'updated_at').compareTo(_time(b, 'updated_at')));
        return {'data': page.take(payload['limit'] as int).toList()};
    }
    throw UnsupportedError('No answer for $event on $topic');
  }

  static DateTime _time(Map<String, dynamic> message, String key) => DateTime.parse(message[key] as String);

  /// A broadcast on [topic], the way the core pushes events: no refs.
  void send(String topic, String event, Map<String, dynamic> payload) {
    for (final ws in _sockets) {
      ws.add(jsonEncode([null, null, topic, event, payload]));
    }
  }

  /// Drops every connection as a lost network would; the socket reconnects.
  Future<void> dropConnections() async {
    final open = [..._sockets];
    _sockets.clear();
    for (final ws in open) {
      await ws.close();
    }
  }

  Future<void> stop() => _server.close(force: true);
}

const _user = 'alice';
const _userTopic = 'chat:user:$_user';
const _us = '+12025550101';
const _bob = '+12025550102';
const _carol = '+12025550103';

String _topic(int groupId) => 'chat:group_mms:$groupId';

/// A moment of the test day, as the core writes it.
String _at(int minute) => DateTime.utc(2026, 12, 14, 10, minute).toIso8601String();

int _usec(int minute) => DateTime.parse(_at(minute)).microsecondsSinceEpoch;

Map<String, dynamic> _group(int id, {bool? muted, String? clearedBefore}) => {
  'id': id,
  'phone_numbers': [_us, _bob, _carol],
  'inserted_at': _at(0),
  'updated_at': _at(0),
  'notifications_muted': muted,
  'notifications_muted_until': null,
  'read_only': false,
  'cleared_before': clearedBefore,
};

Map<String, dynamic> _message(
  int id,
  int groupId, {
  required int created,
  int? updated,
  String status = 'sent',
  List<Map<String, dynamic>> recipients = const [],
}) => {
  'id': id,
  'group_mms_conversation_id': groupId,
  'external_id': null,
  'idempotency_key': 'key-$id',
  'from_phone_number': _us,
  'sending_status': status,
  'recipients': recipients,
  'content': 'message $id',
  'inserted_at': _at(created),
  'updated_at': _at(updated ?? created),
  'deleted_at': null,
};

Map<String, dynamic> _cursor(int groupId, String userId, int minute) => {
  'group_mms_conversation_id': groupId,
  'tenant_id': 't1',
  'user_id': userId,
  'last_read_at': _at(minute),
};

GroupMmsConversation _storedGroup(int id) => GroupMmsConversation(
  id: id,
  phoneNumbers: const [_us, _bob, _carol],
  readOnly: false,
  createdAt: DateTime.parse(_at(0)),
  updatedAt: DateTime.parse(_at(0)),
);

GroupMmsMessage _storedMessage(int id, int groupId, int minute) => GroupMmsMessage(
  id: id,
  idKey: 'key-$id',
  externalId: null,
  conversationId: groupId,
  fromPhoneNumber: _us,
  sendingStatus: SendingStatus.sent,
  content: 'message $id',
  createdAt: DateTime.parse(_at(minute)),
  updatedAt: DateTime.parse(_at(minute)),
  deletedAt: null,
);

void main() {
  late AppDatabase db;
  late GroupMmsRepository repository;
  late _FakeCore core;
  late PhoenixSocket socket;
  late GroupMmsSyncWorker worker;
  late List<GroupMmsEvent> bus;
  late StreamSubscription<GroupMmsEvent> busSub;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repository = GroupMmsRepository(appDatabase: db);
    bus = [];
    busSub = repository.eventBus.listen(bus.add);
    core = _FakeCore();
    await core.start();
  });

  /// Joins the user topic as the messaging bloc does before it starts the
  /// worker, then starts it with throttles short enough for a test.
  Future<void> start({int pageSize = 50}) async {
    socket = PhoenixSocket(
      core.url,
      socketOptions: PhoenixSocketOptions(
        timeout: const Duration(milliseconds: 300),
        reconnectDelays: const [Duration.zero, Duration(milliseconds: 50)],
      ),
    );
    await socket.connect();
    await socket.createUserChannel(_user).join().future;
    worker = GroupMmsSyncWorker(
      socket,
      repository,
      pageSize: pageSize,
      listThrottle: const Duration(milliseconds: 20),
      roomThrottle: const Duration(milliseconds: 20),
    );
    worker.init();
  }

  tearDown(() async {
    worker.dispose();
    // The cancelled loops still sleep out their throttle and may finish a
    // write in flight; the database must outlive them.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    socket.dispose();
    await core.stop();
    await busSub.cancel();
    await db.close();
  });

  Future<bool> eventually(FutureOr<bool> Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      if (await condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return condition();
  }

  Future<List<int>> storedMessageIds(int groupId) async =>
      (await repository.getMessageHistory(groupId)).map((m) => m.id).toList();

  Future<int?> cursorUsec(int groupId, SmsSyncCursorType type) async =>
      (await repository.getSyncCursor(groupId, type))?.microsecondsSinceEpoch;

  /// Starts with one group of [messages] and waits until the first read of it
  /// is stored, so a test can go on from a synced group.
  Future<void> startSynced(int groupId, List<Map<String, dynamic>> messages) async {
    core.userGroupIds = [groupId];
    core.groups[groupId] = _group(groupId);
    core.messages[groupId] = messages;
    await start();
    expect(await eventually(() async => (await storedMessageIds(groupId)).length == messages.length), isTrue);
    expect(await eventually(() async => await cursorUsec(groupId, SmsSyncCursorType.newest) != null), isTrue);
  }

  test(
    'the groups the user topic lists are stored with their mute and read cursors, each read on its own topic',
    () async {
      core.userGroupIds = [31, 32];
      core.groups[31] = _group(31, muted: true);
      core.groups[32] = _group(32);
      core.cursors[31] = [_cursor(31, _user, 3), _cursor(31, 'bob', 5)];
      await start();

      expect(
        await eventually(() async => (await repository.getConversationIds()).toSet().containsAll([31, 32])),
        isTrue,
      );
      expect(core.count(_userTopic, 'group_mms:conversation:get_all'), 1);
      for (final id in [31, 32]) {
        expect(core.count(_topic(id), 'phx_join'), 1);
        expect(core.count(_topic(id), 'group_mms:conversation:get'), greaterThanOrEqualTo(1));
      }
      expect(
        (await repository.getConversationUserSettings(31)).mute,
        const NotificationMute(muted: true),
        reason: 'the mute comes with the conversation and is stored once it has a row',
      );
      expect((await repository.getConversationUserSettings(32)).mute, NotificationMute.none);
      final cursors = await repository.watchMessageReadCursors(31).first;
      expect(cursors.map((c) => (c.userId, c.time.microsecondsSinceEpoch)).toSet(), {
        (_user, _usec(3)),
        ('bob', _usec(5)),
      });
    },
  );

  test('a group read for the first time takes one page of history and sets both sync cursors from it', () async {
    core.userGroupIds = [31];
    core.groups[31] = _group(31);
    core.messages[31] = [
      _message(1, 31, created: 1),
      _message(2, 31, created: 2),
      _message(
        3,
        31,
        created: 3,
        updated: 4,
        status: 'failed',
        recipients: [
          {'phone_number': _bob, 'sending_status': 'delivered', 'sending_failure': null},
          {'phone_number': _carol, 'sending_status': 'failed', 'sending_failure': 'cannot_receive'},
        ],
      ),
    ];
    await start(pageSize: 2);

    expect(await eventually(() async => (await storedMessageIds(31)).length == 2), isTrue);
    expect(await eventually(() async => await cursorUsec(31, SmsSyncCursorType.newest) != null), isTrue);

    expect(await storedMessageIds(31), [3, 2], reason: 'one page, the newest; older pages are the screen\'s to load');
    expect(core.payloads(_topic(31), 'group_mms:message:history').single, {'limit': 2});
    expect(core.count(_topic(31), 'group_mms:message:updates'), 0);
    expect(await cursorUsec(31, SmsSyncCursorType.oldest), _usec(2), reason: 'the oldest of the page, by creation');
    expect(await cursorUsec(31, SmsSyncCursorType.newest), _usec(4), reason: 'the newest of the page, by update');

    final failed = (await repository.getMessageHistory(31)).firstWhere((m) => m.id == 3);
    expect(failed.sendingStatus, SendingStatus.notDelivered);
    expect(failed.recipients, const [
      GroupMmsRecipient(phoneNumber: _bob, sendingStatus: SendingStatus.delivered),
      GroupMmsRecipient(
        phoneNumber: _carol,
        sendingStatus: SendingStatus.notDelivered,
        sendingFailure: DeliveryFailure(DeliveryFailureReason.cannotReceive),
      ),
    ]);
  });

  test('a group with an empty history gets no sync cursor, so its next read asks for history again', () async {
    core.userGroupIds = [31];
    core.groups[31] = _group(31);
    await start();

    expect(await eventually(() => core.count(_topic(31), 'group_mms:message:history') == 1), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(await cursorUsec(31, SmsSyncCursorType.newest), isNull);
    expect(await cursorUsec(31, SmsSyncCursorType.oldest), isNull);

    core.send(_topic(31), 'phx_error', {});
    expect(await eventually(() => core.count(_topic(31), 'group_mms:message:history') == 2), isTrue);
    expect(core.count(_topic(31), 'group_mms:message:updates'), 0);
  });

  test(
    'a group already synced pages its updates from the newest cursor until a short page and moves the cursor',
    () async {
      await repository.upsertConversation(_storedGroup(31));
      await repository.upsertSyncCursor(31, SmsSyncCursorType.newest, DateTime.parse(_at(10)));
      core.userGroupIds = [31];
      core.groups[31] = _group(31);
      core.messages[31] = [
        _message(1, 31, created: 5, updated: 9),
        _message(2, 31, created: 5, updated: 11),
        _message(3, 31, created: 12),
        _message(4, 31, created: 13),
      ];
      await start(pageSize: 2);

      expect(await eventually(() async => (await storedMessageIds(31)).length == 3), isTrue);
      expect(await eventually(() async => await cursorUsec(31, SmsSyncCursorType.newest) == _usec(13)), isTrue);

      expect(await storedMessageIds(31), [4, 3, 2], reason: 'a message changed before the cursor is not read again');
      expect(core.count(_topic(31), 'group_mms:message:history'), 0);
      expect(core.payloads(_topic(31), 'group_mms:message:updates').toList(), [
        {'updated_after': _at(10), 'limit': 2},
        {'updated_after': _at(12), 'limit': 2},
      ], reason: 'a full page asks again from its last update; the short one ends the paging');
    },
  );

  test('a message update on the group topic is stored and moves the newest cursor', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);

    core.send(
      _topic(31),
      'group_mms_message_update',
      _message(
        1,
        31,
        created: 1,
        updated: 7,
        status: 'failed',
        recipients: [
          {'phone_number': _bob, 'sending_status': 'failed', 'sending_failure': 'opted_out'},
        ],
      ),
    );
    core.send(_topic(31), 'group_mms_message_update', _message(2, 31, created: 8));

    expect(await eventually(() async => (await storedMessageIds(31)).length == 2), isTrue);
    expect(await eventually(() async => await cursorUsec(31, SmsSyncCursorType.newest) == _usec(8)), isTrue);
    final updated = (await repository.getMessageHistory(31)).firstWhere((m) => m.id == 1);
    expect(updated.sendingStatus, SendingStatus.notDelivered);
    expect(updated.recipients.single.sendingFailure, const DeliveryFailure(DeliveryFailureReason.optedOut));
    expect(bus.whereType<GroupMmsMessageUpdate>().map((e) => e.message.id), containsAllInOrder([1, 1, 2]));
  });

  test('an unknown event on the group topic is passed over and a read cursor set after it is stored', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);

    core.send(_topic(31), 'group_mms_something_new', {'conversation_id': 31});
    core.send(_topic(31), 'group_mms_conversation_cursor_set', _cursor(31, 'bob', 6));

    expect(
      await eventually(() async => (await repository.watchMessageReadCursors(31).first).any((c) => c.userId == 'bob')),
      isTrue,
    );
    expect(core.count(_topic(31), 'group_mms:conversation:get'), 1, reason: 'neither event restarts the sync');
  });

  test('a mute update on the user topic is stored for the group', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);

    core.send(_userTopic, 'group_mms_conversation_mute_update', {
      'conversation_id': 31,
      'notifications_muted': true,
      'notifications_muted_until': _at(30),
    });

    final expected = NotificationMute(muted: true, mutedUntil: DateTime.parse(_at(30)));
    expect(await eventually(() async => (await repository.getConversationUserSettings(31)).mute == expected), isTrue);
  });

  test('a clear on the user topic drops the history up to the mark and is told on the bus as a delete', () async {
    await startSynced(31, [_message(1, 31, created: 1), _message(2, 31, created: 3)]);

    core.send(_userTopic, 'group_mms_conversation_cleared', {'conversation_id': 31, 'cleared_before': _at(2)});

    expect(await eventually(() async => (await storedMessageIds(31)).length == 1), isTrue);
    expect(await storedMessageIds(31), [2]);
    expect(bus, contains(GroupMmsConversationCleared(31, DateTime.parse(_at(2)))));
    expect(await repository.getConversationIds(), [
      31,
    ], reason: 'a delete for the user hides history; the group stays until the list leaves it out');
  });

  test('a cleared group announced again is read afresh: conversation and history, without what was cleared', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);
    core.send(_userTopic, 'group_mms_conversation_cleared', {'conversation_id': 31, 'cleared_before': _at(2)});
    expect(await eventually(() async => (await storedMessageIds(31)).isEmpty), isTrue);

    // Someone writes to the group again. This fake core does not hide the
    // cleared message from its pages, so only the stored mark keeps it out.
    core.groups[31] = _group(31, clearedBefore: _at(2));
    core.messages[31]!.add(_message(2, 31, created: 5));
    core.send(_userTopic, 'group_mms_conversation_join', {'conversation_id': 31});

    expect(await eventually(() => core.count(_topic(31), 'group_mms:conversation:get') == 2), isTrue);
    expect(await eventually(() async => (await storedMessageIds(31)).isNotEmpty), isTrue);
    expect(await storedMessageIds(31), [2], reason: 'the mark keeps the cleared message out even if a page brings it');
    expect(core.count(_topic(31), 'group_mms:message:history'), 2, reason: 'the clear dropped the sync cursors');
    expect(core.count(_topic(31), 'phx_join'), 1, reason: 'the topic joined before is reused');
  });

  test('a group announced on the user topic is joined and stored', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);
    core.groups[32] = _group(32);
    core.messages[32] = [_message(10, 32, created: 4)];

    core.send(_userTopic, 'group_mms_conversation_join', {'conversation_id': 32});

    expect(await eventually(() async => (await storedMessageIds(32)).length == 1), isTrue);
    expect(core.count(_topic(32), 'phx_join'), 1);
    expect(core.count(_userTopic, 'group_mms:conversation:get_all'), 1, reason: 'the list is not asked again');
  });

  test('stored groups the user no longer holds are deleted, and the topic of a joined one is left', () async {
    // 50 is left from an earlier session and was never joined in this one.
    await repository.upsertConversation(_storedGroup(50));
    core.userGroupIds = [31, 40];
    core.groups[31] = _group(31);
    core.groups[40] = _group(40);
    core.messages[40] = [_message(20, 40, created: 1)];
    await start();

    expect(await eventually(() async => (await repository.getConversationIds()).toSet().containsAll([31, 40])), isTrue);
    expect(await eventually(() async => !(await repository.getConversationIds()).contains(50)), isTrue);
    expect(core.count(_topic(50), 'phx_leave'), 0, reason: 'no topic of it was joined');
    expect(await eventually(() async => (await storedMessageIds(40)).length == 1), isTrue);

    // The user left group 40; the list is read again on the next round, which
    // a disconnect of the user topic starts.
    core.userGroupIds = [31];
    core.send(_userTopic, 'phx_error', {});

    expect(await eventually(() => core.count(_userTopic, 'group_mms:conversation:get_all') == 2), isTrue);
    expect(await eventually(() async => !(await repository.getConversationIds()).contains(40)), isTrue);
    expect(await eventually(() => core.count(_topic(40), 'phx_leave') == 1), isTrue);
    expect(await repository.getConversationIds(), [31]);
    expect(bus, containsAll([const GroupMmsConversationRemove(50), const GroupMmsConversationRemove(40)]));
  });

  test('a refused list keeps the stored groups and their messages and is asked again', () async {
    await repository.upsertConversation(_storedGroup(40));
    await repository.upsertMessage(_storedMessage(20, 40, 1));
    core.refuse = (topic, event) => event == 'group_mms:conversation:get_all';
    await start();

    expect(await eventually(() => core.count(_userTopic, 'group_mms:conversation:get_all') >= 3), isTrue);

    expect(await repository.getConversationIds(), [40]);
    expect(await storedMessageIds(40), [20]);
    expect(bus.whereType<GroupMmsConversationRemove>(), isEmpty);
    expect(core.pushes.where((p) => p.topic.startsWith('chat:group_mms:')), isEmpty);
  });

  test('a refused group read is retried on its topic and the group is stored once it answers', () async {
    var refusals = 2;
    core.refuse = (topic, event) => event == 'group_mms:conversation:get' && refusals-- > 0;
    core.userGroupIds = [31];
    core.groups[31] = _group(31);
    core.messages[31] = [_message(1, 31, created: 1)];
    await start();

    expect(await eventually(() async => (await storedMessageIds(31)).length == 1), isTrue);
    expect(core.count(_topic(31), 'group_mms:conversation:get'), 3);
    expect(core.count(_topic(31), 'group_mms:message:history'), 1, reason: 'nothing is paged before the group is');
    expect(core.count(_topic(31), 'phx_join'), 1, reason: 'the retry stays on the joined topic');
    expect(core.count(_userTopic, 'group_mms:conversation:get_all'), 1, reason: 'one group failing ends no round');
  });

  test('a disconnect of a group topic restarts the sync of that group alone', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);

    core.send(_topic(31), 'phx_error', {});

    expect(await eventually(() => core.count(_topic(31), 'group_mms:conversation:get') == 2), isTrue);
    expect(await eventually(() => core.count(_topic(31), 'group_mms:message:updates') == 1), isTrue);
    expect(core.payloads(_topic(31), 'group_mms:message:updates').single['updated_after'], _at(1));
    expect(core.count(_userTopic, 'group_mms:conversation:get_all'), 1);
    expect(await storedMessageIds(31), [1]);

    core.send(_topic(31), 'group_mms_message_update', _message(2, 31, created: 3));
    expect(await eventually(() async => (await storedMessageIds(31)).length == 2), isTrue);
  });

  test('a dropped socket keeps what is stored and, once back, reads the list and what changed meanwhile', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);

    // Written while the device is offline: only the read after the reconnect
    // can bring it, since no event reaches a dropped socket.
    core.messages[31]!.add(_message(2, 31, created: 3));
    await core.dropConnections();

    expect(await eventually(() => core.count(_userTopic, 'group_mms:conversation:get_all') == 2), isTrue);
    expect(await eventually(() async => (await storedMessageIds(31)).length == 2), isTrue);
    expect(await storedMessageIds(31), [2, 1]);
    expect(core.payloads(_topic(31), 'group_mms:message:updates').last['updated_after'], _at(1));
    expect(await eventually(() async => await cursorUsec(31, SmsSyncCursorType.newest) == _usec(3)), isTrue);
  });

  test('after dispose events on the topics are no longer stored', () async {
    await startSynced(31, [_message(1, 31, created: 1)]);

    worker.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    core.send(_topic(31), 'group_mms_message_update', _message(2, 31, created: 3));
    core.send(_userTopic, 'group_mms_conversation_cleared', {'conversation_id': 31, 'cleared_before': _at(2)});
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(await storedMessageIds(31), [1]);
  });
}
