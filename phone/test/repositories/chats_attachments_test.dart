import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../features/messaging/attachments_fixtures.dart';

void main() {
  late AppDatabase db;
  late ChatsRepository chats;
  late ChatsOutboxRepository outbox;
  late AttachmentsOutboxRepository files;

  final now = DateTime(2026, 12, 17, 12);

  MessageAttachment picture(String id, int position) => MessageAttachment(
    id: id,
    position: position,
    kindName: 'image',
    statusName: 'ready',
    fileName: '$id.jpg',
    contentType: 'image/jpeg',
    size: 100,
    width: 2048,
    height: 1536,
    thumbnailContentType: 'image/jpeg',
    thumbnailWidth: 320,
    thumbnailHeight: 240,
  );

  ChatMessage message(int id, {List<MessageAttachment> attachments = const [], DateTime? deletedAt}) => ChatMessage(
    id: id,
    idKey: 'm$id',
    senderId: 'peer',
    chatId: 7,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: '',
    createdAt: now.add(Duration(minutes: id)),
    updatedAt: now,
    editedAt: null,
    deletedAt: deletedAt,
    attachments: attachments,
  );

  OutboxAttachment file(String id, int position) => OutboxAttachment(
    id: id,
    position: position,
    kind: AttachmentKind.image,
    fileName: '$id.jpg',
    sourcePath: '$id/source.jpg',
    createdAt: now,
  );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    chats = ChatsRepository(appDatabase: db);
    outbox = ChatsOutboxRepository(appDatabase: db);
    files = attachmentsOutboxRepositoryAt(db, '/nowhere/outbox', attachmentsRepositoryAt('/nowhere/cache'));
    await chats.upsertChat(
      Chat(id: 7, type: ChatType.direct, name: null, createdAt: now, updatedAt: now, members: const []),
    );
  });

  tearDown(() => db.close());

  group('a stored message', () {
    test('is read back with its attachments, a page and a single one alike', () async {
      await chats.upsertMessages([
        message(1, attachments: [picture('a', 0), picture('b', 1)]),
        message(2),
        message(3, attachments: [picture('c', 0)]),
      ]);

      final page = await chats.getMessageHistory(7, limit: 2);

      // The page keeps its limit whatever the number of attachments in it.
      expect(page.map((m) => m.id), [3, 2]);
      expect(page.first.attachments, [picture('c', 0)]);
      expect(page.last.attachments, isEmpty);
      expect((await chats.getMessageById(1))!.attachments.map((a) => a.id), ['a', 'b']);
    });

    test('that arrives deleted loses its attachments, and says which, also when stored silently', () async {
      await chats.upsertMessage(message(1, attachments: [picture('a', 0), picture('b', 1)]));
      final removed = <ChatAttachmentsRemove>[];
      final sub = chats.eventBus.listen((event) {
        if (event is ChatAttachmentsRemove) removed.add(event);
      });

      await chats.upsertMessages([message(1, deletedAt: now)], silent: true);
      await Future<void>.delayed(Duration.zero);

      expect(removed.single.attachmentIds, ['a', 'b']);
      expect(removed.single.chatId, 7);
      expect((await chats.getMessageById(1))!.attachments, isEmpty);
      await sub.cancel();
    });
  });

  group('a message not sent yet', () {
    test('is read with its files, and tells who watches the outbox of every step of a file', () async {
      final seen = <List<ChatOutboxMessageEntry>>[];
      final sub = outbox.watchChatOutboxMessages().listen(seen.add);
      await outbox.upsertOutboxMessage(
        ChatOutboxMessageEntry(idKey: 'k1', content: '', chatId: 7, attachments: [file('f1', 0), file('f2', 1)]),
      );

      await files.setStage('f1', OutboxAttachmentStage.uploading, 0.5);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final last = seen.last.single;
      expect(last.attachments.map((f) => f.id), ['f1', 'f2']);
      expect(last.attachments.first.stage, OutboxAttachmentStage.uploading);
      expect(last.attachments.first.progress, 0.5);
      expect((last.filesInWork, last.filesReady, last.filesFailed), (true, false, false));
      await sub.cancel();
    });

    test('written again does not take back what the attachments outbox worker wrote to its files', () async {
      final entry = ChatOutboxMessageEntry(idKey: 'k1', content: '', chatId: 7, attachments: [file('f1', 0)]);
      await outbox.upsertOutboxMessage(entry);
      await files.setUploaded('f1', 'core-1');

      // The worker of messages counts a failed send by writing the entry.
      await outbox.upsertOutboxMessage(entry.incAttempt());

      final read = (await outbox.getChatOutboxMessages()).single;
      expect(read.sendAttempts, 1);
      expect(read.attachments.single.attachmentId, 'core-1');
      expect(read.filesReady, isTrue);
    });

    test('a text has no files and is ready at once', () async {
      await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k1', content: 'hi', chatId: 7));

      final read = (await outbox.getChatOutboxMessages()).single;
      expect(read.attachments, isEmpty);
      expect((read.filesReady, read.filesFailed, read.filesInWork), (true, false, false));
    });

    test('thrown away takes its files with it', () async {
      await outbox.upsertOutboxMessage(
        ChatOutboxMessageEntry(idKey: 'k1', content: '', chatId: 7, attachments: [file('f1', 0)]),
      );

      await outbox.deleteOutboxMessage('k1');

      expect(await files.getFiles(), isEmpty);
      // A step still running on the file is told so by its next write.
      expect(await files.setStage('f1', OutboxAttachmentStage.uploading, 0.9), isFalse);
    });

    test(
      'whose kind takes no files any more loses them: a text is left to go, one of files alone is removed',
      () async {
        await outbox.upsertOutboxMessage(
          ChatOutboxMessageEntry(idKey: 'k1', content: 'look', chatId: 7, attachments: [file('f1', 0), file('f2', 1)]),
        );
        await outbox.upsertOutboxMessage(
          ChatOutboxMessageEntry(idKey: 'k2', content: ' ', chatId: 7, attachments: [file('f3', 0)]),
        );
        await outbox.upsertOutboxMessage(const ChatOutboxMessageEntry(idKey: 'k3', content: 'hi', chatId: 7));

        final removed = await outbox.dropOutboxFiles();

        expect(removed.map((f) => f.id), unorderedEquals(['f1', 'f2', 'f3']));
        expect(await files.getFiles(), isEmpty);
        final left = await outbox.getChatOutboxMessages();
        expect(left.map((e) => (e.idKey, e.content)), unorderedEquals([('k1', 'look'), ('k3', 'hi')]));
        // Nothing to wait for any more: the worker of messages sends it as a text.
        expect(left.every((e) => e.attachments.isEmpty && e.filesReady), isTrue);
      },
    );

    test('a failed one keeps its failure once its files are taken off: the user still decides', () async {
      await outbox.upsertOutboxMessage(
        ChatOutboxMessageEntry(idKey: 'k1', content: 'look', chatId: 7, attachments: [file('f1', 0)]).toFailed(),
      );

      await outbox.dropOutboxFiles();

      final left = (await outbox.getChatOutboxMessages()).single;
      expect(left.isFailed, isTrue);
      expect(left.attachments, isEmpty);
    });

    test(
      'changed by the user loses the files taken off, keeps the rest where they now stand and adds new picks',
      () async {
        await outbox.upsertOutboxMessage(
          ChatOutboxMessageEntry(
            idKey: 'k1',
            content: '',
            chatId: 7,
            attachments: [file('f1', 0), file('f2', 1), file('f3', 2)],
          ),
        );
        await files.setUploaded('f3', 'core-3');
        await files.setFailure('f1', 'not_prepared');
        final failed = (await outbox.getChatOutboxMessages()).single;
        await outbox.updateOutboxMessageSending(failed.toFailed('attachment_failed'));

        final removed = await outbox.replaceOutboxMessage(failed.copyWith(content: 'see these'), [
          failed.attachments[2].copyWithPosition(0),
          file('f4', 1),
        ]);

        expect(removed.map((f) => f.id), ['f1', 'f2']);
        final read = (await outbox.getChatOutboxMessages()).single;
        expect(read.content, 'see these');
        expect(read.isFailed, isFalse);
        expect(read.idKey, 'k1');
        expect(read.attachments.map((f) => (f.id, f.position, f.attachmentId)), [('f3', 0, 'core-3'), ('f4', 1, null)]);
        expect(read.attachments.every((f) => !f.isFailed && f.attempts == 0), isTrue);
      },
    );
  });
}
