import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:logging/logging.dart';
import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import 'attachments_fixtures.dart';

class _MockPhoenixSocket extends Mock implements PhoenixSocket {}

class _MockGroupMmsRepository extends Mock implements GroupMmsRepository {}

class _MockConversationOutboxRepository extends Mock implements ConversationOutboxRepository {}

/// An outbox that cannot store a message at all, as a full or broken database.
class _BrokenOutbox extends GroupMmsOutboxRepository {
  _BrokenOutbox({required super.appDatabase});

  @override
  Future<int> upsertOutboxMessage(GroupMmsOutboxMessageEntry entry) => Future.error(StateError('disk full'));
}

const _me = '+12025550101';
const _bob = '+12025550102';
const _ann = '+12025550103';
const _numbers = [_me, _bob, _ann];

// Whole seconds: the outbox stores times in seconds, so a finer time would not
// read back equal.
final _at = DateTime(2026, 12, 15, 10);

GroupMmsConversation _group({int id = 10, List<String> numbers = _numbers, bool readOnly = false}) {
  return GroupMmsConversation(id: id, phoneNumbers: numbers, readOnly: readOnly, createdAt: _at, updatedAt: _at);
}

GroupMmsMessage _message(int id, DateTime at, {int conversationId = 10, String from = _bob, String? idKey}) {
  return GroupMmsMessage(
    id: id,
    idKey: idKey,
    externalId: null,
    conversationId: conversationId,
    fromPhoneNumber: from,
    sendingStatus: SendingStatus.delivered,
    content: 'message $id',
    createdAt: at,
    updatedAt: at,
    deletedAt: null,
  );
}

GroupMmsOutboxMessageEntry _entry(String idKey, DateTime at, {List<String> to = const [_bob, _ann], int? groupId}) {
  return GroupMmsOutboxMessageEntry(
    idKey: idKey,
    fromPhoneNumber: _me,
    toPhoneNumbers: to,
    content: 'text of $idKey',
    conversationId: groupId,
    createdAt: at,
  );
}

void main() {
  late AppDatabase db;
  late GroupMmsOutboxRepository outbox;
  late _MockGroupMmsRepository repository;
  late StreamController<GroupMmsEvent> events;
  late List<GroupMmsConversationCubit> opened;

  setUpAll(() {
    registerFallbackValue(SmsSyncCursorType.oldest);
  });

  setUp(() {
    // The outbox is the real one over an in-memory database: what the cubit
    // decides about sending, retrying and discarding shows in what is stored,
    // and the screen follows the same table through its watch.
    db = AppDatabase(NativeDatabase.memory());
    outbox = GroupMmsOutboxRepository(appDatabase: db);
    // The conversation side is a mock so that each test decides what is stored
    // and when the reads answer.
    repository = _MockGroupMmsRepository();
    events = StreamController.broadcast();
    opened = [];
    when(() => repository.eventBus).thenAnswer((_) => events.stream);
    when(() => repository.getSyncCursor(any(), any())).thenAnswer((_) async => null);
    when(() => repository.watchMessageReadCursors(any())).thenAnswer((_) => const Stream.empty());
  });

  tearDown(() async {
    for (final cubit in opened) {
      if (!cubit.isClosed) await cubit.close();
    }
    await events.close();
    await db.close();
  });

  GroupMmsConversationCubit open({
    int? conversationId,
    List<String> numbers = const [],
    GroupMmsOutboxRepository? via,
  }) {
    final cubit = GroupMmsConversationCubit(
      _MockPhoenixSocket(),
      repository,
      via ?? outbox,
      _MockConversationOutboxRepository(),
      attachmentsOutboxRepositoryWithoutFiles(db),
      conversationId: conversationId,
      numbers: numbers,
    );
    opened.add(cubit);
    return cubit;
  }

  void stored(GroupMmsConversation group, {List<GroupMmsMessage> history = const []}) {
    when(() => repository.getConversation(group.id)).thenAnswer((_) async => group);
    when(() => repository.getMessageHistory(group.id, to: any(named: 'to'))).thenAnswer((_) async => history);
  }

  // An outbox row that names its group needs the group's row: the column is a
  // foreign key, as on the device.
  Future<void> storeGroupRow(GroupMmsConversation group) =>
      GroupMmsRepository(appDatabase: db).upsertConversation(group);

  group('loading', () {
    test('a group opened by its id shows its history, read cursors and only its own outbox, as one thread', () async {
      final group = _group();
      final older = _message(1, _at);
      final newer = _message(2, _at.add(const Duration(minutes: 2)), from: _ann);
      stored(group, history: [newer, older]);
      final cursor = GroupMmsMessageReadCursor(conversationId: 10, tenantId: 't', userId: 'u', time: _at);
      when(() => repository.watchMessageReadCursors(10)).thenAnswer((_) => Stream.value([cursor]));
      await storeGroupRow(group);
      final failed = _entry('failed', _at.add(const Duration(minutes: 1)), groupId: 10).toFailed('group_mms_toll_free');
      final pending = _entry('pending', _at.add(const Duration(minutes: 3)), groupId: 10);
      final elsewhere = _entry('elsewhere', _at, to: const ['+12025550104', '+12025550105']);
      for (final entry in [failed, pending, elsewhere]) {
        await outbox.upsertOutboxMessage(entry);
      }

      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      final state = cubit.state;
      expect(state.status, GroupMmsConversationStatus.ready);
      expect(state.conversation, group);
      expect(state.numbers, _numbers);
      expect(state.messages, [newer, older]);
      expect(state.readCursors, [cursor]);
      // The outbox is matched by the set of numbers: another group's entry stays out.
      expect(state.outboxMessages.map((e) => e.idKey), unorderedEquals(['failed', 'pending']));

      // What the screen builds of it: the pending send newest of all, the
      // failed one kept at the time it was sent, between the stored messages.
      final thread = OutboxThread.of(messages: state.messages, outbox: state.outboxMessages);
      expect(thread.sending.map((e) => e.idKey), ['pending']);
      expect(thread.rows.map((r) => r.message?.id ?? r.outbox!.idKey), [2, 'failed', 1]);
    });

    test('a new set of numbers is ready at once, sorted and without duplicates, with no conversation', () async {
      when(() => repository.findConversationByPhoneNumbers(any())).thenAnswer((_) async => null);

      final cubit = open(numbers: const [_ann, _me, _bob, _me]);
      await pumpEventQueue();

      expect(cubit.state.status, GroupMmsConversationStatus.ready);
      expect(cubit.state.conversation, isNull);
      expect(cubit.state.numbers, _numbers);
      expect(cubit.state.messages, isEmpty);
      // Nothing is stored for a group that does not exist yet.
      verifyNever(() => repository.getMessageHistory(any(), to: any(named: 'to')));
      final asked = verify(() => repository.findConversationByPhoneNumbers(captureAny())).captured.single;
      expect(asked, _numbers);
    });

    test('a set of numbers that is already a group opens that group', () async {
      final group = _group();
      stored(group, history: [_message(1, _at)]);
      when(() => repository.findConversationByPhoneNumbers(any())).thenAnswer((_) async => group);

      final cubit = open(numbers: _numbers);
      await pumpEventQueue();

      expect(cubit.state.conversation, group);
      expect(cubit.state.messages.map((m) => m.id), [1]);
    });

    test('a new set adopts the group its first message made, and ignores another group', () async {
      when(() => repository.findConversationByPhoneNumbers(any())).thenAnswer((_) async => null);
      final group = _group();
      stored(group, history: [_message(1, _at)]);
      final cubit = open(numbers: _numbers);
      await pumpEventQueue();

      events.add(GroupMmsConversationUpdate(_group(id: 11, numbers: const [_me, '+12025550104', '+12025550105'])));
      await pumpEventQueue();
      expect(cubit.state.conversation, isNull);

      events.add(GroupMmsConversationUpdate(group));
      await pumpEventQueue();
      expect(cubit.state.conversation, group);
      expect(cubit.state.messages.map((m) => m.id), [1]);
    });

    test('a group opened by its id and not stored waits, then opens when it is synced', () async {
      when(() => repository.getConversation(10)).thenAnswer((_) async => null);
      when(() => repository.getMessageHistory(10, to: any(named: 'to'))).thenAnswer((_) async => [_message(1, _at)]);
      await outbox.upsertOutboxMessage(_entry('pending', _at));

      final cubit = open(conversationId: 10);
      await pumpEventQueue();
      expect(cubit.state.status, GroupMmsConversationStatus.loading);
      expect(cubit.state.outboxMessages, isEmpty);

      // Another group of the same numbers is not the one this screen was opened by.
      events.add(GroupMmsConversationUpdate(_group(id: 12)));
      await pumpEventQueue();
      expect(cubit.state.status, GroupMmsConversationStatus.loading);

      events.add(GroupMmsConversationUpdate(_group()));
      await pumpEventQueue();
      expect(cubit.state.status, GroupMmsConversationStatus.ready);
      expect(cubit.state.conversation?.id, 10);
      expect(cubit.state.messages.map((m) => m.id), [1]);
      expect(cubit.state.outboxMessages.map((e) => e.idKey), ['pending']);
    });

    test('a message that arrives while the history is read is merged over it, not lost under it', () async {
      final history = Completer<List<GroupMmsMessage>>();
      when(() => repository.getConversation(10)).thenAnswer((_) async => _group());
      when(() => repository.getMessageHistory(10, to: any(named: 'to'))).thenAnswer((_) => history.future);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      final arrived = _message(3, _at.add(const Duration(minutes: 5)));
      final edited = _message(2, _at.add(const Duration(minutes: 2)), from: _ann);
      // The edit first: an update older than every message the screen holds is
      // left for the history to bring (mergeUpdateWith), and while the history
      // is read the screen holds only what arrived meanwhile.
      events.add(GroupMmsMessageUpdate(edited));
      events.add(GroupMmsMessageUpdate(arrived));
      // A message of another group is not this screen's.
      events.add(GroupMmsMessageUpdate(_message(9, _at, conversationId: 11)));
      await pumpEventQueue();
      expect(cubit.state.messages.map((m) => m.id), [3, 2]);

      history.complete([_message(2, _at.add(const Duration(minutes: 2))), _message(1, _at)]);
      await pumpEventQueue();

      expect(cubit.state.messages.map((m) => m.id), [3, 2, 1]);
      // The update is newer than the read, so it is what stays.
      expect(cubit.state.messages[1], edited);
    });

    test('a load that fails shows the error, and restart loads again', () async {
      var calls = 0;
      when(() => repository.getConversation(10)).thenAnswer((_) async {
        if (calls++ == 0) throw StateError('database locked');
        return _group();
      });
      when(() => repository.getMessageHistory(10, to: any(named: 'to'))).thenAnswer((_) async => [_message(1, _at)]);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();
      expect(cubit.state.status, GroupMmsConversationStatus.error);

      cubit.restart();
      await pumpEventQueue();

      expect(cubit.state.status, GroupMmsConversationStatus.ready);
      expect(cubit.state.messages.map((m) => m.id), [1]);
    });

    test('an update of the open group replaces it: a group grown read-only is read-only on screen', () async {
      stored(_group());
      final cubit = open(conversationId: 10);
      await pumpEventQueue();
      expect(cubit.state.readOnly, isFalse);

      events.add(GroupMmsConversationUpdate(_group(readOnly: true)));
      await pumpEventQueue();

      expect(cubit.state.readOnly, isTrue);
    });

    test('a group removed or cleared elsewhere leaves the screen; another group does not', () async {
      for (final event in [const GroupMmsConversationRemove(10), GroupMmsConversationCleared(10, _at)]) {
        stored(_group());
        final cubit = open(conversationId: 10);
        await pumpEventQueue();

        events.add(const GroupMmsConversationRemove(11));
        await pumpEventQueue();
        expect(cubit.state.status, GroupMmsConversationStatus.ready, reason: '$event');

        events.add(event);
        await pumpEventQueue();
        expect(cubit.state.status, GroupMmsConversationStatus.left, reason: '$event');
        await cubit.close();
      }
    });
  });

  group('sending', () {
    test('a message to a stored group goes to the outbox from the user number to the others', () async {
      final group = _group();
      stored(group);
      await storeGroupRow(group);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      expect(await cubit.sendMessage('hello', _me), isTrue);
      await pumpEventQueue();

      final entry = (await outbox.getOutboxMessages()).single;
      expect(entry.fromPhoneNumber, _me);
      expect(entry.toPhoneNumbers, [_bob, _ann]..sort());
      expect(entry.content, 'hello');
      expect(entry.conversationId, 10);
      expect(entry.isFailed, isFalse);
      expect(entry.createdAt, isNotNull);
      // The screen shows it from the outbox while it is on its way.
      expect(cubit.state.outboxMessages.map((e) => e.idKey), [entry.idKey]);
    });

    test('the first message to a new set goes to the outbox by its numbers alone', () async {
      when(() => repository.findConversationByPhoneNumbers(any())).thenAnswer((_) async => null);
      final cubit = open(numbers: _numbers);
      await pumpEventQueue();

      expect(await cubit.sendMessage('hello', _me), isTrue);

      final entry = (await outbox.getOutboxMessages()).single;
      expect(entry.conversationId, isNull);
      expect(entry.phoneNumbers.toSet(), _numbers.toSet());
    });

    test('a message to a group gone from this device a moment ago is kept and sent by its numbers', () async {
      // The cubit still holds the group, but its row is gone: storing the
      // entry with the group's id fails on the foreign key.
      stored(_group());
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      expect(await cubit.sendMessage('hello', _me), isTrue);

      final entry = (await outbox.getOutboxMessages()).single;
      expect(entry.conversationId, isNull);
      expect(entry.content, 'hello');
      expect(entry.toPhoneNumbers, [_bob, _ann]..sort());
    });

    test('when the outbox cannot store it at all, the field keeps the text', () async {
      stored(_group());
      final cubit = open(conversationId: 10, via: _BrokenOutbox(appDatabase: db));
      await pumpEventQueue();

      expect(await cubit.sendMessage('hello', _me), isFalse);
      expect(await outbox.getOutboxMessages(), isEmpty);
    });

    test('a read-only group takes no message', () async {
      final group = _group(readOnly: true);
      stored(group);
      await storeGroupRow(group);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      expect(cubit.state.readOnly, isTrue);
      expect(await cubit.sendMessage('hello', _me), isFalse);
      expect(await outbox.getOutboxMessages(), isEmpty);
    });

    test('a number that is not one of the group, as when the user holds none of its numbers, sends nothing', () async {
      final group = _group();
      stored(group);
      await storeGroupRow(group);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      expect(await cubit.sendMessage('hello', '+12025550199'), isFalse);
      expect(await outbox.getOutboxMessages(), isEmpty);
    });
  });

  group('failed entries', () {
    late GroupMmsConversationCubit cubit;
    late GroupMmsOutboxMessageEntry failed;

    setUp(() async {
      final group = _group();
      stored(group);
      await storeGroupRow(group);
      failed = _entry('k1', _at, groupId: 10).incAttempt().toFailed('group_mms_toll_free');
      await outbox.upsertOutboxMessage(failed);
      cubit = open(conversationId: 10);
      await pumpEventQueue();
      expect(cubit.state.outboxMessages.single.isFailed, isTrue);
    });

    test('retry puts the entry back to pending with fresh attempts, the same key and a new time', () async {
      await cubit.retryFailed(cubit.state.outboxMessages.single);
      await pumpEventQueue();

      final entry = (await outbox.getOutboxMessages()).single;
      expect((entry.idKey, entry.isFailed, entry.sendAttempts), ('k1', false, 0));
      // Sent again, it is the newest of the thread, not left at its old place.
      expect(entry.createdAt!.isAfter(_at), isTrue);
      expect(cubit.state.outboxMessages.single.isFailed, isFalse);
    });

    test('retry drops the refusal code of the failed send', () async {
      await cubit.retryFailed(cubit.state.outboxMessages.single);

      expect((await outbox.getOutboxMessages()).single.failureCode, isNull);
    });

    test('discard removes the entry from the outbox and from the screen', () async {
      await cubit.discardMessage(cubit.state.outboxMessages.single);
      await pumpEventQueue();

      expect(await outbox.getOutboxMessages(), isEmpty);
      expect(cubit.state.outboxMessages, isEmpty);
    });
  });

  group('read cursor', () {
    test('reading a stored group queues its read cursor at the time read', () async {
      final group = _group();
      stored(group);
      await storeGroupRow(group);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      await cubit.userReadUntilUpdate(_at);

      final cursor = (await outbox.getOutboxReadCursors()).single;
      expect((cursor.conversationId, cursor.time), (10, _at));
    });

    test('a group not made yet has nothing to mark read', () async {
      when(() => repository.findConversationByPhoneNumbers(any())).thenAnswer((_) async => null);
      final cubit = open(numbers: _numbers);
      await pumpEventQueue();

      await cubit.userReadUntilUpdate(_at);

      expect(await outbox.getOutboxReadCursors(), isEmpty);
    });
  });

  group('close', () {
    late List<LogRecord> warnings;
    late StreamSubscription<LogRecord> logs;

    // A late emit inside the load is caught by the load's own try and logged,
    // not thrown: a warning of the cubit is how it would show.
    setUp(() {
      warnings = [];
      logs = Logger.root.onRecord
          .where((r) => r.loggerName == 'GroupMmsConversationCubit' && r.level >= Level.WARNING)
          .listen(warnings.add);
    });

    tearDown(() => logs.cancel());

    test('closed while the conversation is read, it emits nothing when the read answers', () async {
      final read = Completer<GroupMmsConversation?>();
      when(() => repository.getConversation(10)).thenAnswer((_) => read.future);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      await cubit.close();
      read.complete(_group());
      await pumpEventQueue();

      expect(cubit.state.status, GroupMmsConversationStatus.loading);
      expect(warnings, isEmpty);
      verifyNever(() => repository.getMessageHistory(any(), to: any(named: 'to')));
    });

    test('closed while the history is read, it emits nothing and follows no read cursors', () async {
      final history = Completer<List<GroupMmsMessage>>();
      when(() => repository.getConversation(10)).thenAnswer((_) async => _group());
      when(() => repository.getMessageHistory(10, to: any(named: 'to'))).thenAnswer((_) => history.future);
      final cubit = open(conversationId: 10);
      await pumpEventQueue();

      await cubit.close();
      history.complete([_message(1, _at)]);
      await pumpEventQueue();

      expect(cubit.state.messages, isEmpty);
      expect(warnings, isEmpty);
      verifyNever(() => repository.watchMessageReadCursors(any()));
    });

    test('once closed, it no longer listens to the group events', () async {
      stored(_group());
      final cubit = open(conversationId: 10);
      await pumpEventQueue();
      expect(events.hasListener, isTrue);

      await cubit.close();

      expect(events.hasListener, isFalse);
    });
  });
}
