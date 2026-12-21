import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'package:app_database/app_database.dart';

void main() {
  late AppDatabase database;
  ChatsDao chats() => database.chatsDao;
  AttachmentsDao dao() => database.attachmentsDao;

  ChatMessageData message(int id, {int? deletedAtUsec}) => ChatMessageData(
    id: id,
    idKey: 'k$id',
    senderId: 'peer',
    chatId: 1,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: 'message $id',
    createdAtRemoteUsec: id * 100,
    updatedAtRemoteUsec: id * 100,
    editedAtRemoteUsec: null,
    deletedAtRemoteUsec: deletedAtUsec,
  );

  MessageAttachmentData attachment(String id, int messageId, int position, {String kind = 'image'}) =>
      MessageAttachmentData(id: id, chatMessageId: messageId, position: position, kind: kind, status: 'ready');

  OutboxAttachmentData file(String id, String entry, int position, {DateTime? at, String? sourcePath}) =>
      OutboxAttachmentData(
        id: id,
        chatOutboxIdKey: entry,
        position: position,
        kind: 'image',
        sourcePath: sourcePath ?? '$id/source.jpg',
        attempts: 0,
        interruptions: 0,
        createdAt: at ?? DateTime(2026, 12, 17, 10),
      );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await chats().upsertChat(
      ChatData(
        id: 1,
        type: ChatTypeEnum.direct,
        name: null,
        createdAtRemote: DateTime.utc(2026, 12, 14),
        updatedAtRemote: DateTime.utc(2026, 12, 14),
      ),
    );
  });
  tearDown(() => database.close());

  group('attachments of stored messages', () {
    test('a message is stored with its attachments, read back per message in the order of their position', () async {
      await chats().upsertChatMessages(
        [message(1), message(2), message(3)],
        attachments: {
          1: [attachment('b', 1, 1), attachment('a', 1, 0)],
          3: [attachment('c', 3, 0, kind: 'hologram')],
        },
      );

      final read = await dao().getOfMessages(ConversationKindEnum.chat, [1, 2, 3]);

      expect(read.map((a) => (a.chatMessageId, a.id)), [(1, 'a'), (1, 'b'), (3, 'c')]);
      // A kind this build does not know is stored as it came.
      expect(read.last.kind, 'hologram');
      expect(await dao().getOfMessages(ConversationKindEnum.chat, [2]), isEmpty);
      expect(await dao().getOfMessages(ConversationKindEnum.chat, const []), isEmpty);
    });

    test('the kinds of all stored attachments are answered by their ids', () async {
      await chats().upsertChatMessage(message(1));
      await dao().replaceOfMessage(ConversationKindEnum.chat, 1, [
        attachment('a', 1, 0, kind: 'video'),
        attachment('b', 1, 1, kind: 'hologram'),
      ]);

      expect(await dao().getKinds(), {'a': 'video', 'b': 'hologram'});
    });

    test('storing a message again replaces its attachments and answers the ids it no longer has', () async {
      await chats().upsertChatMessage(message(1), attachments: [attachment('a', 1, 0), attachment('b', 1, 1)]);

      final removed = await chats().upsertChatMessage(
        message(1),
        attachments: [attachment('b', 1, 0), attachment('c', 1, 1)],
      );

      expect(removed, ['a']);
      expect((await dao().getOfMessages(ConversationKindEnum.chat, [1])).map((a) => (a.id, a.position)), [
        ('b', 0),
        ('c', 1),
      ]);
    });

    test('a message that arrives deleted, with no attachments, loses the ones it had', () async {
      await chats().upsertChatMessage(message(1), attachments: [attachment('a', 1, 0)]);

      final removed = await chats().upsertChatMessages([message(1, deletedAtUsec: 500)], attachments: {1: const []});

      expect(removed, ['a']);
      expect(await dao().getOfMessages(ConversationKindEnum.chat, [1]), isEmpty);
    });

    test('a message stored again with nothing said of its attachments keeps them', () async {
      // A core of the release before attachments says nothing of them, and
      // saying nothing is not "there are none".
      await chats().upsertChatMessage(message(1), attachments: [attachment('a', 1, 0)]);
      await chats().upsertChatMessages(
        [message(2)],
        attachments: {
          2: [attachment('b', 2, 0)],
        },
      );

      final single = await chats().upsertChatMessage(message(1));
      final page = await chats().upsertChatMessages([message(1), message(2)]);

      expect([...single, ...page], isEmpty);
      expect((await dao().getOfMessages(ConversationKindEnum.chat, [1, 2])).map((a) => a.id), ['a', 'b']);
    });

    test('the attachments go with their message and with its chat', () async {
      await chats().upsertChatMessage(message(1), attachments: [attachment('a', 1, 0)]);

      await chats().deleteChatById(1);

      expect(await database.select(database.messageAttachmentsTable).get(), isEmpty);
    });
  });

  group('files of messages not sent yet', () {
    setUp(() async {
      for (final key in ['m1', 'm2']) {
        await chats().upsertChatOutboxMessage(
          ChatOutboxMessageData(
            idKey: key,
            chatId: 1,
            content: '',
            sendAttempts: 0,
            state: ChatOutboxDataState.pending,
          ),
        );
      }
    });

    test('the queue is every file, oldest first and each message in the order of its files', () async {
      await dao().insertOutboxRows([
        file('c', 'm2', 0, at: DateTime(2026, 12, 17, 11)),
        file('b', 'm1', 1),
        file('a', 'm1', 0),
      ]);

      expect((await dao().getOutbox()).map((f) => f.id), ['a', 'b', 'c']);
      expect((await dao().getOutboxOfEntries(ConversationKindEnum.chat, ['m1'])).map((f) => f.id), ['a', 'b']);
    });

    test('a row is written alone and by its id; a row that is gone is not brought back', () async {
      await dao().insertOutboxRows([file('a', 'm1', 0), file('b', 'm1', 1)]);

      final written = await dao().updateOutboxRow(
        'a',
        const OutboxAttachmentDataCompanion(stage: Value('uploading'), progress: Value(0.5)),
      );
      final missing = await dao().updateOutboxRow('gone', const OutboxAttachmentDataCompanion(stage: Value('x')));

      expect((written, missing), (1, 0));
      final rows = await dao().getOutbox();
      expect(rows.map((f) => (f.id, f.stage, f.progress)), [('a', 'uploading', 0.5), ('b', null, null)]);
    });

    test('writing the files of an entry again leaves the rows the worker has been writing', () async {
      await dao().insertOutboxRows([file('a', 'm1', 0)]);
      await dao().updateOutboxRow('a', const OutboxAttachmentDataCompanion(attachmentId: Value('core-a')));

      await dao().insertOutboxRows([file('a', 'm1', 0), file('b', 'm1', 1)]);

      expect((await dao().getOutbox()).map((f) => (f.id, f.attachmentId)), [('a', 'core-a'), ('b', null)]);
    });

    test('the rows the user took off a message are removed, the others stay', () async {
      await dao().insertOutboxRows([file('f1', 'm1', 0), file('f2', 'm1', 1), file('f3', 'm1', 2)]);

      expect(await dao().deleteOutboxRows(['f2', 'nothing']), 1);
      expect(await dao().deleteOutboxRows(const []), 0);

      expect((await dao().getOutboxOfEntries(ConversationKindEnum.chat, ['m1'])).map((f) => f.id), ['f1', 'f3']);
    });

    test('the files of an entry the user changed: removed, kept where they now stand, added, retried', () async {
      await dao().insertOutboxRows([file('f1', 'm1', 0), file('f2', 'm1', 1), file('f3', 'm1', 2), file('o', 'm2', 0)]);
      await dao().updateOutboxRow(
        'f3',
        const OutboxAttachmentDataCompanion(attachmentId: Value('core-3'), failure: Value('x'), attempts: Value(3)),
      );

      final removed = await dao().replaceOutboxOfEntry(ConversationKindEnum.chat, 'm1', [
        file('f3', 'm1', 0),
        file('f4', 'm1', 1),
      ]);

      expect(removed, ['f1', 'f2']);
      final rows = await dao().getOutboxOfEntries(ConversationKindEnum.chat, ['m1']);
      // A kept row keeps what the worker wrote to it but its position and its
      // count, which start over.
      expect(rows.map((f) => (f.id, f.position, f.attachmentId, f.failure, f.attempts)), [
        ('f3', 0, 'core-3', null, 0),
        ('f4', 1, null, null, 0),
      ]);
      // The files of another entry are not touched.
      expect((await dao().getOutboxOfEntries(ConversationKindEnum.chat, ['m2'])).map((f) => f.id), ['o']);
    });

    test('the files of an entry made again lose what was made and uploaded, but not a forwarded one', () async {
      await dao().insertOutboxRows([file('f1', 'm1', 0), file('f2', 'm1', 1), file('o', 'm2', 0)]);
      const made = OutboxAttachmentDataCompanion(
        preparedPath: Value('x/prepared.jpg'),
        thumbnailPath: Value('x/thumbnail.jpg'),
        attachmentId: Value('core-x'),
        size: Value(900),
        stage: Value('uploading'),
        progress: Value(0.4),
      );
      await dao().updateOutboxRow('f1', made);
      await dao().updateOutboxRow('o', made);
      // No copy of its own: the attachment of another message, passed on.
      await dao().updateOutboxRow(
        'f2',
        const OutboxAttachmentDataCompanion(sourcePath: Value(null), attachmentId: Value('core-of-another')),
      );

      await dao().remakeOutboxOfEntry(ConversationKindEnum.chat, 'm1');

      final rows = {for (final row in await dao().getOutbox()) row.id: row};
      final f1 = rows['f1']!;
      expect(
        (f1.preparedPath, f1.thumbnailPath, f1.attachmentId, f1.size, f1.stage, f1.progress),
        (null, null, null, null, null, null),
      );
      expect(f1.sourcePath, isNotNull);
      expect(rows['f2']!.attachmentId, 'core-of-another');
      // Another entry's file is not touched.
      expect((rows['o']!.preparedPath, rows['o']!.attachmentId, rows['o']!.size), ('x/prepared.jpg', 'core-x', 900));
    });

    test('at start no stage runs: every stage and progress is cleared, what was finished stays', () async {
      await dao().insertOutboxRows([file('a', 'm1', 0)]);
      await dao().updateOutboxRow(
        'a',
        const OutboxAttachmentDataCompanion(
          preparedPath: Value('a/prepared.jpg'),
          stage: Value('uploading'),
          progress: Value(0.7),
        ),
      );

      await dao().clearOutboxStages(interruptedStage: 'preparing');

      final row = (await dao().getOutbox()).single;
      expect((row.stage, row.progress, row.preparedPath), (null, null, 'a/prepared.jpg'));
      // The app ended in an upload: nothing to count.
      expect(row.interruptions, 0);
    });

    test('at start a row left in the interrupted stage is counted, each time, and a retry forgets it', () async {
      await dao().insertOutboxRows([file('a', 'm1', 0), file('b', 'm1', 1)]);

      for (var times = 1; times <= 2; times++) {
        await dao().updateOutboxRow('a', const OutboxAttachmentDataCompanion(stage: Value('preparing')));
        await dao().clearOutboxStages(interruptedStage: 'preparing');

        final rows = {for (final row in await dao().getOutbox()) row.id: row};
        expect((rows['a']!.stage, rows['a']!.interruptions), (null, times));
        expect(rows['b']!.interruptions, 0);
      }

      // With no stage left, a start counts nothing.
      await dao().clearOutboxStages(interruptedStage: 'preparing');
      expect((await dao().getOutbox()).first.interruptions, 2);

      await dao().retryOutboxOfEntry(ConversationKindEnum.chat, 'm1');
      expect((await dao().getOutbox()).first.interruptions, 0);
    });

    test(
      'a retry clears the failure and the count of an entry; uploads are forgotten only for files of its own',
      () async {
        await dao().insertOutboxRows([file('a', 'm1', 0), file('b', 'm2', 0)]);
        await database.customStatement("""
        INSERT INTO outbox_attachments (id, chat_outbox_id_key, position, kind, attachment_id, created_at)
        VALUES ('forwarded', 'm1', 1, 'image', 'core-f', 1756684800)
      """);
        for (final id in ['a', 'b']) {
          await dao().updateOutboxRow(
            id,
            OutboxAttachmentDataCompanion(
              failure: const Value('attempts_spent'),
              attempts: const Value(7),
              attachmentId: Value('core-$id'),
            ),
          );
        }

        await dao().retryOutboxOfEntry(ConversationKindEnum.chat, 'm1');
        await dao().forgetUploadsOfEntry(ConversationKindEnum.chat, 'm1');

        final rows = {for (final row in await dao().getOutbox()) row.id: row};
        expect((rows['a']!.failure, rows['a']!.attempts, rows['a']!.attachmentId), (null, 0, null));
        // A forwarded attachment has no file here to upload again.
        expect(rows['forwarded']!.attachmentId, 'core-f');
        expect((rows['b']!.failure, rows['b']!.attempts, rows['b']!.attachmentId), ('attempts_spent', 7, 'core-b'));
      },
    );

    test('the files go with their entry, whoever removes it', () async {
      await dao().insertOutboxRows([file('a', 'm1', 0), file('b', 'm2', 0)]);

      // The stored copy of the message arrives: the entry is carried out.
      await chats().upsertChatMessage(
        ChatMessageData(
          id: 9,
          idKey: 'm1',
          senderId: 'me',
          chatId: 1,
          content: '',
          createdAtRemoteUsec: 1,
          updatedAtRemoteUsec: 1,
        ),
      );
      expect((await dao().getOutbox()).map((f) => f.id), ['b']);

      await chats().deleteChatOutboxMessage('m2');
      expect(await dao().getOutbox(), isEmpty);
    });

    test('a change of a file is told to those who watch the queue', () async {
      await dao().insertOutboxRows([file('a', 'm1', 0)]);
      final changes = <void>[];
      final sub = dao().watchOutboxChanges().listen(changes.add);

      await dao().updateOutboxRow('a', const OutboxAttachmentDataCompanion(progress: Value(0.3)));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(changes, isNotEmpty);
      await sub.cancel();
    });
  });

  group('attachments of SMS and group messages', () {
    SmsMessageData sms(int id, {String? idKey, int? deletedAtUsec}) => SmsMessageData(
      id: id,
      idKey: idKey ?? 's$id',
      externalId: null,
      conversationId: 5,
      fromPhoneNumber: '+12125550101',
      toPhoneNumber: '+19404060052',
      sendingStatus: SendingStatusEnum.delivered,
      content: '',
      createdAtRemoteUsec: id * 100,
      updatedAtRemoteUsec: id * 100,
      deletedAtRemoteUsec: deletedAtUsec,
    );

    GroupMmsMessageData groupMessage(int id, {String? idKey}) => GroupMmsMessageData(
      id: id,
      idKey: idKey,
      externalId: null,
      conversationId: 31,
      fromPhoneNumber: '+12125550101',
      sendingStatus: SendingStatusEnum.delivered,
      recipients: const [],
      content: '',
      createdAtRemoteUsec: id * 100,
      updatedAtRemoteUsec: id * 100,
      deletedAtRemoteUsec: null,
    );

    MessageAttachmentData ofSms(String id, int messageId, int position) =>
        MessageAttachmentData(id: id, smsMessageId: messageId, position: position, kind: 'image', status: 'ready');

    MessageAttachmentData ofGroup(String id, int messageId, int position) => MessageAttachmentData(
      id: id,
      groupMmsMessageId: messageId,
      position: position,
      kind: 'file',
      status: 'importing',
    );

    OutboxAttachmentData smsFile(String id, String entry, int position) => OutboxAttachmentData(
      id: id,
      smsOutboxIdKey: entry,
      position: position,
      kind: 'image',
      sourcePath: '$id/source.jpg',
      attempts: 0,
      interruptions: 0,
      createdAt: DateTime(2026, 12, 17, 10),
    );

    OutboxAttachmentData groupFile(String id, String entry, int position) => OutboxAttachmentData(
      id: id,
      groupMmsOutboxIdKey: entry,
      position: position,
      kind: 'image',
      sourcePath: '$id/source.jpg',
      attempts: 0,
      interruptions: 0,
      createdAt: DateTime(2026, 12, 17, 10),
    );

    setUp(() async {
      await database.smsDao.upsertConversation(
        SmsConversationData(
          id: 5,
          firstPhoneNumber: '+19404060052',
          secondPhoneNumber: '+12125550101',
          createdAtRemote: DateTime.utc(2026, 12, 14),
          updatedAtRemote: DateTime.utc(2026, 12, 14),
        ),
      );
      await database.groupMmsDao.upsertConversation(
        GroupMmsConversationData(
          id: 31,
          phoneNumbers: '+12125550101,+13105550102,+19404060052',
          readOnly: false,
          createdAtRemote: DateTime.utc(2026, 12, 14),
          updatedAtRemote: DateTime.utc(2026, 12, 14),
        ),
      );
    });

    test('each kind reads its own: a chat, an SMS and a group message of one id do not mix', () async {
      await chats().upsertChatMessage(message(1), attachments: [attachment('chat-a', 1, 0)]);
      await database.smsDao.upsertMessage(sms(1), attachments: [ofSms('sms-b', 1, 1), ofSms('sms-a', 1, 0)]);
      await database.groupMmsDao.upsertMessages(
        [groupMessage(1)],
        attachments: {
          1: [ofGroup('group-a', 1, 0)],
        },
      );

      expect((await dao().getOfMessages(ConversationKindEnum.chat, [1])).map((a) => a.id), ['chat-a']);
      expect((await dao().getOfMessages(ConversationKindEnum.sms, [1])).map((a) => a.id), ['sms-a', 'sms-b']);
      expect((await dao().getOfMessages(ConversationKindEnum.groupMms, [1])).map((a) => a.id), ['group-a']);
    });

    test('an SMS stored again replaces its attachments and answers those it no longer has', () async {
      await database.smsDao.upsertMessages(
        [sms(1), sms(2)],
        attachments: {
          1: [ofSms('a', 1, 0)],
          2: [ofSms('b', 2, 0)],
        },
      );

      final removed = await database.smsDao.upsertMessages(
        [sms(1, deletedAtUsec: 500), sms(2)],
        attachments: {1: const [], 2: const []},
      );

      expect(removed, ['a', 'b']);
      expect(await dao().getOfMessages(ConversationKindEnum.sms, [1, 2]), isEmpty);
    });

    test('an SMS and a group message stored again with nothing said of their attachments keep them', () async {
      await database.smsDao.upsertMessage(sms(1), attachments: [ofSms('a', 1, 0)]);
      await database.groupMmsDao.upsertMessages(
        [groupMessage(1)],
        attachments: {
          1: [ofGroup('b', 1, 0)],
        },
      );

      final single = await database.smsDao.upsertMessage(sms(1));
      final page = await database.smsDao.upsertMessages([sms(1)]);
      final group = await database.groupMmsDao.upsertMessages([groupMessage(1)]);

      expect([...single, ...page, ...group.removedAttachments], isEmpty);
      expect((await dao().getOfMessages(ConversationKindEnum.sms, [1])).map((a) => a.id), ['a']);
      expect((await dao().getOfMessages(ConversationKindEnum.groupMms, [1])).map((a) => a.id), ['b']);
    });

    test('a group message that changes kind as it leaves importing is stored over its row', () async {
      await database.groupMmsDao.upsertMessages(
        [groupMessage(1)],
        attachments: {
          1: [ofGroup('a', 1, 0)],
        },
      );

      final result = await database.groupMmsDao.upsertMessages(
        [groupMessage(1)],
        attachments: {
          1: [ofGroup('a', 1, 0).copyWith(kind: 'image', status: 'ready')],
        },
      );

      expect(result.removedAttachments, isEmpty);
      final read = (await dao().getOfMessages(ConversationKindEnum.groupMms, [1])).single;
      expect((read.kind, read.status), ('image', 'ready'));
    });

    test('a group message the user cleared away is not stored, nor are its attachments', () async {
      await database.groupMmsDao.clearConversation(31, 150);

      final result = await database.groupMmsDao.upsertMessages(
        [groupMessage(1), groupMessage(2)],
        attachments: {
          1: [ofGroup('a', 1, 0)],
          2: [ofGroup('b', 2, 0)],
        },
      );

      expect(result.stored.map((m) => m.id), [2]);
      expect(await database.select(database.messageAttachmentsTable).get(), hasLength(1));
    });

    test('the attachments of group messages go with the history a clear takes away', () async {
      await database.groupMmsDao.upsertMessages(
        [groupMessage(1)],
        attachments: {
          1: [ofGroup('a', 1, 0)],
        },
      );

      await database.groupMmsDao.clearConversation(31, 100);

      expect(await database.select(database.messageAttachmentsTable).get(), isEmpty);
    });

    test('the files of an unsent SMS and group message are read, retried and forgotten by their kind', () async {
      await database.smsDao.upsertOutboxMessage(
        const SmsOutboxMessageData(
          idKey: 'e1',
          fromPhoneNumber: '+19404060052',
          toPhoneNumber: '+12125550101',
          content: '',
          sendAttempts: 0,
          state: ChatOutboxDataState.pending,
        ),
      );
      await database.groupMmsDao.upsertOutboxMessage(
        const GroupMmsOutboxMessageData(
          idKey: 'e1',
          fromPhoneNumber: '+19404060052',
          toPhoneNumbers: '+12125550101,+13105550102',
          content: '',
          sendAttempts: 0,
          state: ChatOutboxDataState.pending,
        ),
      );
      await dao().insertOutboxRows([smsFile('s', 'e1', 0), groupFile('g', 'e1', 0)]);
      for (final id in ['s', 'g']) {
        await dao().updateOutboxRow(
          id,
          OutboxAttachmentDataCompanion(failure: const Value('attempts_spent'), attachmentId: Value('core-$id')),
        );
      }

      expect((await dao().getOutboxOfEntries(ConversationKindEnum.sms, ['e1'])).map((f) => f.id), ['s']);
      expect((await dao().getOutboxOfEntries(ConversationKindEnum.groupMms, ['e1'])).map((f) => f.id), ['g']);

      await dao().retryOutboxOfEntry(ConversationKindEnum.sms, 'e1');
      await dao().forgetUploadsOfEntry(ConversationKindEnum.groupMms, 'e1');

      final rows = {for (final row in await dao().getOutbox()) row.id: row};
      expect((rows['s']!.failure, rows['s']!.attachmentId), (null, 'core-s'));
      expect((rows['g']!.failure, rows['g']!.attachmentId), ('attempts_spent', null));
    });

    test('the files of an unsent SMS and group message go when the stored copy settles the entry', () async {
      await database.smsDao.upsertOutboxMessage(
        const SmsOutboxMessageData(
          idKey: 'e-sms',
          fromPhoneNumber: '+19404060052',
          toPhoneNumber: '+12125550101',
          content: '',
          sendAttempts: 0,
          state: ChatOutboxDataState.pending,
        ),
      );
      await database.groupMmsDao.upsertOutboxMessage(
        const GroupMmsOutboxMessageData(
          idKey: 'e-group',
          fromPhoneNumber: '+19404060052',
          toPhoneNumbers: '+12125550101,+13105550102',
          content: '',
          sendAttempts: 0,
          state: ChatOutboxDataState.pending,
        ),
      );
      await dao().insertOutboxRows([smsFile('s', 'e-sms', 0), groupFile('g', 'e-group', 0)]);

      await database.smsDao.upsertMessage(sms(7, idKey: 'e-sms'));
      expect((await dao().getOutbox()).map((f) => f.id), ['g']);

      await database.groupMmsDao.upsertMessages([groupMessage(7, idKey: 'e-group')]);
      expect(await dao().getOutbox(), isEmpty);
    });
  });
}
