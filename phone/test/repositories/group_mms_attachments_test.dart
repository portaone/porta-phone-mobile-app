import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../features/messaging/attachments_fixtures.dart';

const _us = '+12025550101';
const _a = '+12025550102';
const _b = '+12025550103';

void main() {
  late AppDatabase db;
  late GroupMmsRepository groups;
  late GroupMmsOutboxRepository outbox;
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

  GroupMmsMessage message(int id, {List<MessageAttachment> attachments = const [], DateTime? deletedAt}) =>
      GroupMmsMessage(
        id: id,
        idKey: 'm$id',
        externalId: null,
        conversationId: 7,
        fromPhoneNumber: _a,
        sendingStatus: SendingStatus.delivered,
        content: '',
        createdAt: now.add(Duration(minutes: id)),
        updatedAt: now,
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

  GroupMmsOutboxMessageEntry entry(String key, {List<OutboxAttachment> attachments = const [], String content = ''}) =>
      GroupMmsOutboxMessageEntry(
        idKey: key,
        fromPhoneNumber: _us,
        toPhoneNumbers: const [_a, _b],
        content: content,
        conversationId: 7,
        createdAt: now,
        attachments: attachments,
      );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    groups = GroupMmsRepository(appDatabase: db);
    outbox = GroupMmsOutboxRepository(appDatabase: db);
    files = attachmentsOutboxRepositoryAt(db, '/nowhere/outbox', attachmentsRepositoryAt('/nowhere/cache'));
    await groups.upsertConversation(
      GroupMmsConversation(id: 7, phoneNumbers: const [_us, _a, _b], readOnly: false, createdAt: now, updatedAt: now),
    );
  });

  tearDown(() => db.close());

  group('a stored message', () {
    test('is read back with its attachments, a page and the newest alike', () async {
      await groups.upsertMessages([
        message(1, attachments: [picture('a', 0), picture('b', 1)]),
        message(2),
        message(3, attachments: [picture('c', 0)]),
      ]);

      final page = await groups.getMessageHistory(7, limit: 2);

      // The page keeps its limit whatever the number of attachments in it.
      expect(page.map((m) => m.id), [3, 2]);
      expect(page.first.attachments, [picture('c', 0)]);
      expect(page.last.attachments, isEmpty);
      expect((await groups.getLastMessage(7))!.attachments.map((a) => a.id), ['c']);
      expect((await groups.getMessageHistory(7)).last.attachments.map((a) => a.id), ['a', 'b']);
    });

    test('that arrives deleted loses its attachments, and says which, also when stored silently', () async {
      await groups.upsertMessage(message(1, attachments: [picture('a', 0), picture('b', 1)]));
      final removed = <GroupMmsAttachmentsRemove>[];
      final sub = groups.eventBus.listen((event) {
        if (event is GroupMmsAttachmentsRemove) removed.add(event);
      });

      await groups.upsertMessages([message(1, deletedAt: now)], silent: true);
      await Future<void>.delayed(Duration.zero);

      expect(removed.single.attachmentIds, ['a', 'b']);
      expect(removed.single.conversationId, 7);
      expect((await groups.getMessageHistory(7)).single.attachments, isEmpty);
      await sub.cancel();
    });

    test('the user cleared away is not stored, nor are its attachments', () async {
      await groups.clearConversation(7, now.add(const Duration(minutes: 1)), deleted: true);

      final kept = await groups.upsertMessages([
        message(1, attachments: [picture('a', 0)]),
        message(2, attachments: [picture('b', 0)]),
      ]);

      expect(kept.map((m) => m.id), [2]);
      expect((await groups.getMessageHistory(7)).single.attachments.map((a) => a.id), ['b']);
      expect(await db.select(db.messageAttachmentsTable).get(), hasLength(1));
    });

    test('heads its conversation in the list with its attachments: one of files alone is shown by them', () async {
      await groups.upsertMessages([
        message(1, attachments: [picture('a', 0)]),
        message(2, attachments: [picture('b', 0), picture('c', 1)]),
      ]);

      final rows = await groups.watchConversationsWithLastMessages().first;

      final (_, last) = rows.single;
      expect(last!.id, 2);
      expect(last.attachments.map((a) => a.id), ['b', 'c']);
    });
  });

  group('a message not sent yet', () {
    test('is read with its files, and tells who watches the outbox of every step of a file', () async {
      final seen = <List<GroupMmsOutboxMessageEntry>>[];
      final sub = outbox.watchOutboxMessages().listen(seen.add);
      await outbox.upsertOutboxMessage(entry('k1', attachments: [file('f1', 0), file('f2', 1)]));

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
      final sent = entry('k1', attachments: [file('f1', 0)]);
      await outbox.upsertOutboxMessage(sent);
      await files.setUploaded('f1', 'core-1');

      // The worker of messages counts a failed send by writing the entry.
      await outbox.upsertOutboxMessage(sent.incAttempt());

      final read = (await outbox.getOutboxMessages()).single;
      expect(read.sendAttempts, 1);
      expect(read.attachments.single.attachmentId, 'core-1');
      expect(read.filesReady, isTrue);
    });

    test('a text has no files and is ready at once', () async {
      await outbox.upsertOutboxMessage(entry('k1', content: 'hi'));

      final read = (await outbox.getOutboxMessages()).single;
      expect(read.attachments, isEmpty);
      expect((read.filesReady, read.filesFailed, read.filesInWork), (true, false, false));
    });

    test('thrown away takes its files with it', () async {
      await outbox.upsertOutboxMessage(entry('k1', attachments: [file('f1', 0)]));

      await outbox.deleteOutboxMessage('k1');

      expect(await files.getFiles(), isEmpty);
      // A step still running on the file is told so by its next write.
      expect(await files.setStage('f1', OutboxAttachmentStage.uploading, 0.9), isFalse);
    });

    test(
      'whose kind takes no files any more loses them: a text is left to go, one of files alone is removed',
      () async {
        await outbox.upsertOutboxMessage(entry('k1', content: 'look', attachments: [file('f1', 0), file('f2', 1)]));
        await outbox.upsertOutboxMessage(entry('k2', attachments: [file('f3', 0)]));
        await outbox.upsertOutboxMessage(entry('k3', content: 'hi'));

        final removed = await outbox.dropOutboxFiles();

        expect(removed.map((f) => f.id), unorderedEquals(['f1', 'f2', 'f3']));
        expect(await files.getFiles(), isEmpty);
        final left = await outbox.getOutboxMessages();
        expect(left.map((e) => (e.idKey, e.content)), unorderedEquals([('k1', 'look'), ('k3', 'hi')]));
        expect(left.every((e) => e.attachments.isEmpty && e.filesReady), isTrue);
      },
    );

    test(
      'changed by the user loses the files taken off, keeps the rest where they now stand and adds new picks',
      () async {
        await outbox.upsertOutboxMessage(entry('k1', attachments: [file('f1', 0), file('f2', 1), file('f3', 2)]));
        await files.setUploaded('f3', 'core-3');
        await files.setFailure('f1', 'not_prepared');
        final failed = (await outbox.getOutboxMessages()).single;
        await outbox.updateOutboxMessageSending(failed.toFailed('attachment_failed'));

        final removed = await outbox.replaceOutboxMessage(failed.copyWith(content: 'see these'), [
          failed.attachments[2].copyWithPosition(0),
          file('f4', 1),
        ]);

        expect(removed.map((f) => f.id), ['f1', 'f2']);
        final read = (await outbox.getOutboxMessages()).single;
        expect(read.content, 'see these');
        expect(read.isFailed, isFalse);
        expect(read.idKey, 'k1');
        expect(read.attachments.map((f) => (f.id, f.position, f.attachmentId)), [('f3', 0, 'core-3'), ('f4', 1, null)]);
      },
    );

    test('whose uploads the core no longer has forgets them, but only those of files of its own', () async {
      await outbox.upsertOutboxMessage(entry('k1', attachments: [file('f1', 0)]));
      await files.setUploaded('f1', 'core-1');

      expect(await outbox.forgetOutboxMessageUploads((await outbox.getOutboxMessages()).single), 1);

      expect((await outbox.getOutboxMessages()).single.attachments.single.attachmentId, isNull);
    });
  });
}
