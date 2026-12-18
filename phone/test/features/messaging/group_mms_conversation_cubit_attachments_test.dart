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

const _me = '+12025550101';
const _bob = '+12025550102';
const _ann = '+12025550103';

void main() {
  late AppDatabase db;
  late Directory root;
  late String outboxPath;
  late AttachmentsRepository cache;
  late GroupMmsOutboxRepository outbox;
  late AttachmentsOutboxRepository files;
  late GroupMmsConversationCubit cubit;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    root = Directory.systemTemp.createTempSync('group_mms_conversation_cubit_attachments_test_');
    outboxPath = '${root.path}/outbox';
    cache = attachmentsRepositoryAt('${root.path}/cache');
    outbox = GroupMmsOutboxRepository(appDatabase: db);
    files = attachmentsOutboxRepositoryAt(db, outboxPath, cache);
    // A new group, opened by its numbers: its first message makes it.
    cubit = GroupMmsConversationCubit(
      _MockPhoenixSocket(),
      GroupMmsRepository(appDatabase: db),
      outbox,
      ConversationOutboxRepository(appDatabase: db),
      numbers: const [_me, _bob, _ann],
      attachmentsOutboxRepository: files,
    );
    await cubit.stream.firstWhere((state) => state.status == GroupMmsConversationStatus.ready);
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

  Future<GroupMmsOutboxMessageEntry> queued() async => (await outbox.getOutboxMessages()).single;

  test('a message goes into the outbox with all its picked files in one entry, in their order', () async {
    // With no limits given, whatever is handed over is one message.
    final kept = await cubit.sendMessage(
      '',
      _me,
      files: [
        for (final id in ['f1', 'f2', 'f3']) await picked(id),
      ],
    );

    expect(kept, isTrue);
    final entry = await queued();
    expect((entry.content, entry.fromPhoneNumber), ('', _me));
    expect(entry.toPhoneNumbers, [_bob, _ann]);
    expect(entry.attachments.map((f) => '${f.id}:${f.position}'), ['f1:0', 'f2:1', 'f3:2']);
    expect((await files.getFiles()).map((f) => (f.kind, f.entryKey)).toSet(), {
      (ConversationKind.groupMms, entry.idKey),
    });
  });

  test('files that do not fit one message by the limits go as several, from the same number', () async {
    // The bar asked the user before this.
    const limits = AttachmentsInfo(kinds: ['image'], maxCount: 2, maxMessageSize: 1000);

    final kept = await cubit.sendMessage(
      'look',
      _me,
      files: [
        for (final id in ['f1', 'f2', 'f3']) await picked(id),
      ],
      limits: limits,
    );

    expect(kept, isTrue);
    final entries = (await outbox.getOutboxMessages())..sort((a, b) => b.content.compareTo(a.content));
    expect(entries.map((e) => (e.content, e.fromPhoneNumber)), [('look', _me), ('', _me)]);
    expect(entries.map((e) => e.attachments.map((f) => f.id).toList()), [
      ['f1', 'f2'],
      ['f3'],
    ]);
  });

  test('Retry of a message that failed for a file lets its files go on from their finished stages', () async {
    await cubit.sendMessage('', _me, files: [await picked('f1'), await picked('f2')]);
    final entry = await queued();
    await files.setUploaded('f1', 'core-1');
    await files.setFailure('f2', 'attempts_spent');
    await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('attachment_failed'));

    await cubit.retryFailed(await queued());

    final retried = await queued();
    expect((retried.isFailed, retried.failureCode, retried.sendAttempts), (false, null, 0));
    expect(retried.attachments.map((f) => (f.attachmentId, f.failure)), [('core-1', null), (null, null)]);
  });

  test('Delete of a message, failed or with its files on their way, takes its files with it', () async {
    await cubit.sendMessage('', _me, files: [await picked('f1')]);
    await files.setStage('f1', OutboxAttachmentStage.uploading, 0.5);

    await cubit.discardMessage(await queued());

    expect(await outbox.getOutboxMessages(), isEmpty);
    expect(await files.getFiles(), isEmpty);
    expect(Directory('$outboxPath/f1').existsSync(), isFalse);
  });

  test('a failed message is sent again as the user changed it, still one message under its own key', () async {
    final first = await picked('f1');
    await cubit.sendMessage('two', _me, files: [first, await picked('f2')]);
    final entry = await queued();
    await files.setUploaded('f1', 'core-1');
    await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('mms_media_too_large'));
    final failed = await queued();

    await cubit.resendChanged(failed, 'one and a new one', files: [await picked('f3'), first]);

    final changed = await queued();
    expect(
      (changed.idKey, changed.content, changed.isFailed, changed.failureCode, changed.sendAttempts),
      (failed.idKey, 'one and a new one', false, null, 0),
    );
    expect(changed.attachments.map((f) => (f.id, f.position, f.attachmentId)), [
      ('f3', 0, null),
      // What is on the core already is not uploaded again.
      ('f1', 1, 'core-1'),
    ]);
    // The file taken off is gone from the device.
    expect(Directory('$outboxPath/f2').existsSync(), isFalse);
  });
}
