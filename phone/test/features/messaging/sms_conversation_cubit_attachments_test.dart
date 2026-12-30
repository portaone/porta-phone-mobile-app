import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import 'attachments_fixtures.dart';

class _MockPhoenixSocket extends Mock implements PhoenixSocket {}

const _us = '+12025550101';
const _them = '+12025550102';

void main() {
  late AppDatabase db;
  late Directory root;
  late String outboxPath;
  late AttachmentsRepository cache;
  late SmsOutboxRepository outbox;
  late AttachmentsOutboxRepository files;
  late SmsConversationCubit cubit;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    root = Directory.systemTemp.createTempSync('sms_conversation_cubit_attachments_test_');
    outboxPath = '${root.path}/outbox';
    cache = attachmentsRepositoryAt('${root.path}/cache');
    outbox = SmsOutboxRepository(appDatabase: db);
    files = attachmentsOutboxRepositoryAt(db, outboxPath, cache);
    final sms = SmsRepository(appDatabase: db);
    // A message goes from the user's own number of the two.
    await sms.upsertUserSmsNumbers([_us]);
    cubit = SmsConversationCubit(
      (firstNumber: _us, secondNumber: _them, recipientId: null),
      _MockPhoenixSocket(),
      sms,
      outbox,
      ConversationOutboxRepository(appDatabase: db),
      files,
    );
    // The cubit prepares itself from the constructor; let that settle.
    await cubit.stream.firstWhere((state) => state is SCSReady);
  });

  tearDown(() async {
    await cubit.close();
    cache.dispose();
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// A picture as it stands after the pick: the app's copy in its folder.
  Future<ComposeAttachment> picked(String id) async {
    final sourcePath = await files.adoptPicked(id, 'IMG_$id.JPG', Stream.value([1, 2, 3]));
    return ComposeAttachment(
      id: id,
      kind: AttachmentKind.image,
      fileName: 'IMG_$id.JPG',
      sourcePath: sourcePath,
      file: files.file(sourcePath),
      size: 1,
    );
  }

  Future<SmsOutboxMessageEntry> queued() async => (await outbox.getOutboxMessages()).single;

  test('a message goes into the outbox with all its picked files in one entry, in their order', () async {
    // With no limits given, whatever is handed over is one message.
    await cubit.sendMessage(
      'look',
      files: [
        for (final id in ['f1', 'f2', 'f3', 'f4', 'f5']) await picked(id),
      ],
    );

    final entry = await queued();
    expect((entry.content, entry.fromPhoneNumber, entry.toPhoneNumber), ('look', _us, _them));
    expect(entry.attachments.map((f) => '${f.id}:${f.position}'), ['f1:0', 'f2:1', 'f3:2', 'f4:3', 'f5:4']);
    expect(entry.filesReady, isFalse);
    expect((await files.getFiles()).map((f) => (f.kind, f.entryKey)).toSet(), {(ConversationKind.sms, entry.idKey)});
  });

  group('files that do not fit one message by the limits', () {
    // Ten bytes and two files a message; the bar asked the user before this.
    const limits = AttachmentsInfo(kinds: ['image', 'document'], maxCount: 2, maxMessageSize: 10);

    Future<ComposeAttachment> document(String id, int size) async {
      final sourcePath = await files.adoptPicked(id, '$id.pdf', Stream.value(List.filled(size, 1)));
      return ComposeAttachment(
        id: id,
        kind: AttachmentKind.document,
        fileName: '$id.pdf',
        sourcePath: sourcePath,
        file: files.file(sourcePath),
        size: size,
      );
    }

    Future<List<SmsOutboxMessageEntry>> byContent() async =>
        (await outbox.getOutboxMessages())..sort((a, b) => b.content.compareTo(a.content));

    test('go as several messages, in the order picked and the text with the first', () async {
      await cubit.sendMessage(
        'look',
        files: [await document('a', 6), await document('b', 6), await document('c', 3)],
        limits: limits,
      );

      final entries = await byContent();
      expect(entries.map((e) => e.content), ['look', '']);
      expect(entries.map((e) => e.attachments.map((f) => f.id).toList()), [
        ['a'],
        ['b', 'c'],
      ]);
      expect(entries.map((e) => e.idKey).toSet(), hasLength(2));
    });

    test('of a failed message changed by the user: it stays itself, and what is over goes after it', () async {
      await cubit.sendMessage('one', files: [await document('a', 6)], limits: limits);
      final entry = await queued();
      await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('mms_media_too_large'));
      final failed = await queued();
      final sourcePath = failed.attachments.single.sourcePath!;
      final kept = ComposeAttachment.takenBack(failed.attachments.single, sourcePath, files.file(sourcePath));

      await cubit.resendChanged(failed, 'two', files: [kept, await document('b', 6)], limits: limits);

      final entries = await byContent();
      expect(entries.map((e) => (e.idKey == entry.idKey, e.content)), [(true, 'two'), (false, '')]);
      expect(entries.map((e) => e.attachments.map((f) => f.id).toList()), [
        ['a'],
        ['b'],
      ]);
    });

    ComposeAttachment takenBack(OutboxAttachment row) =>
        ComposeAttachment.takenBack(row, row.sourcePath!, files.file(row.sourcePath!));

    test('a kept file that falls into a further message keeps its copy; only a file taken off loses it', () async {
      // Written before the limit was what it is now: three files in one message.
      await cubit.sendMessage('one', files: [await document('a', 6), await document('b', 3), await document('d', 1)]);
      final entry = await queued();
      await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('mms_media_too_large'));
      final failed = await queued();
      final [a, b, _] = failed.attachments;

      // The user takes d off and puts a new file first: a and b no longer fit beside it.
      await cubit.resendChanged(
        failed,
        'two',
        files: [await document('c', 6), takenBack(a), takenBack(b)],
        limits: limits,
      );

      final entries = await byContent();
      expect(entries.map((e) => (e.idKey == entry.idKey, e.content)), [(true, 'two'), (false, '')]);
      expect(entries.map((e) => e.attachments.map((f) => f.id).toList()), [
        ['c'],
        ['a', 'b'],
      ]);
      // What is still to be sent is there to be sent from.
      for (final id in ['a', 'b', 'c']) {
        expect(File('$outboxPath/$id/source.pdf').existsSync(), isTrue, reason: id);
      }
      expect(Directory('$outboxPath/d').existsSync(), isFalse);
    });

    test('a file added to a failed message has its kept files made again, each for its new part', () async {
      await cubit.sendMessage('one', files: [await document('a', 6)], limits: limits);
      final entry = await queued();
      // Made and on the core already, as large as the whole message let it be.
      await files.setUploaded('a', 'core-a');
      await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed());
      final failed = await queued();

      await cubit.resendChanged(
        failed,
        'two',
        files: [takenBack(failed.attachments.single), await document('b', 3)],
        limits: limits,
      );

      final changed = await queued();
      expect(changed.attachments.map((f) => (f.id, f.attachmentId, f.isPrepared)), [
        ('a', null, false),
        ('b', null, false),
      ]);
      expect(File('$outboxPath/a/source.pdf').existsSync(), isTrue);
    });

    test('with nothing added the kept files of a failed message go on from where they stand', () async {
      await cubit.sendMessage('one', files: [await document('a', 6), await document('b', 3)], limits: limits);
      final entry = await queued();
      await files.setUploaded('a', 'core-a');
      await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed());
      final failed = await queued();

      // Only b is taken off.
      await cubit.resendChanged(failed, 'two', files: [takenBack(failed.attachments.first)], limits: limits);

      expect((await queued()).attachments.map((f) => (f.id, f.attachmentId)), [('a', 'core-a')]);
    });
  });

  test('Retry of a message that failed for a file lets its files go on from their finished steps', () async {
    await cubit.sendMessage('', files: [await picked('f1'), await picked('f2')]);
    final entry = await queued();
    await files.setUploaded('f1', 'core-1');
    await files.setFailure('f2', 'attempts_spent');
    await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('attachment_failed'));

    await cubit.retryFailed(SmsOutboxMessageFailure(await queued()));

    final retried = await queued();
    expect((retried.isFailed, retried.failureCode, retried.sendAttempts), (false, null, 0));
    expect(retried.attachments.map((f) => (f.attachmentId, f.failure)), [('core-1', null), (null, null)]);
  });

  test('Delete of a failed message, and of one whose files are on their way, takes its files with it', () async {
    await cubit.sendMessage('', files: [await picked('f1')]);
    await outbox.updateOutboxMessageSending((await queued()).toFailed('mms_media_too_large'));

    await cubit.discardFailed(SmsOutboxMessageFailure(await queued()));

    expect(await outbox.getOutboxMessages(), isEmpty);
    expect(await files.getFiles(), isEmpty);
    expect(Directory('$outboxPath/f1').existsSync(), isFalse);

    await cubit.sendMessage('', files: [await picked('f2')]);
    await files.setStage('f2', OutboxAttachmentStage.preparing, 0.4);

    await cubit.discardMessage(await queued());

    expect(await outbox.getOutboxMessages(), isEmpty);
    expect(Directory('$outboxPath/f2').existsSync(), isFalse);
  });

  test('a failed message is sent again as the user changed it, still one message under its own key', () async {
    final first = await picked('f1');
    await cubit.sendMessage('three', files: [first, await picked('f2'), await picked('f3')]);
    final entry = await queued();
    await files.setUploaded('f1', 'core-1');
    await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('mms_media_too_large'));
    final failed = await queued();

    // The heavy file is taken off, a new one picked, and the kept ones change places.
    final third = ComposeAttachment(
      id: 'f3',
      kind: AttachmentKind.image,
      fileName: 'IMG_f3.JPG',
      sourcePath: files.relative('f3', 'source.jpg'),
      file: files.file(files.relative('f3', 'source.jpg')),
      size: 1,
      hasOutboxRow: true,
    );
    await cubit.resendChanged(failed, 'two and one', files: [third, first, await picked('f4')]);

    final changed = await queued();
    expect(
      (changed.idKey, changed.content, changed.isFailed, changed.failureCode, changed.sendAttempts),
      (failed.idKey, 'two and one', false, null, 0),
    );
    expect(changed.attachments.map((f) => (f.id, f.position, f.attachmentId)), [
      ('f3', 0, null),
      // What is on the core already is not uploaded again.
      ('f1', 1, 'core-1'),
      ('f4', 2, null),
    ]);
    expect(Directory('$outboxPath/f2').existsSync(), isFalse);
    expect(Directory('$outboxPath/f1').existsSync(), isTrue);
  });
}
