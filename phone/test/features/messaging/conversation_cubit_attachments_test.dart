import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/features/chat_conversation/cubit/conversation_cubit.dart';
import 'package:webtrit_phone/features/messaging/services/outbox/attachments_outbox_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import 'attachments_fixtures.dart';

class _MockPhoenixSocket extends Mock implements PhoenixSocket {}

void main() {
  late AppDatabase db;
  late Directory root;
  late String outboxPath;
  late AttachmentsRepository cache;
  late ChatsOutboxRepository outbox;
  late AttachmentsOutboxRepository files;
  late ConversationCubit cubit;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    root = Directory.systemTemp.createTempSync('conversation_cubit_attachments_test_');
    outboxPath = '${root.path}/outbox';
    cache = attachmentsRepositoryAt('${root.path}/cache');
    outbox = ChatsOutboxRepository(appDatabase: db);
    files = attachmentsOutboxRepositoryAt(db, outboxPath, cache);
    final chats = ChatsRepository(appDatabase: db);
    final now = DateTime.now();
    await chats.upsertChat(
      Chat(id: 7, type: ChatType.direct, name: null, createdAt: now, updatedAt: now, members: const []),
    );
    cubit = ConversationCubit(
      (chatId: 7, participantId: null),
      _MockPhoenixSocket(),
      chats,
      outbox,
      ConversationOutboxRepository(appDatabase: db),
      files,
    );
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

  /// The outbox once it holds [count] messages, waited for a bounded while:
  /// the cubit does not await the write of a send, so it is still on its way
  /// when the call returns. Each message is written with its files in one
  /// transaction, so a message read here has all of them.
  Future<List<ChatOutboxMessageEntry>> allQueued([int count = 1]) async {
    for (var i = 0; i < 100; i++) {
      final entries = await outbox.getChatOutboxMessages();
      if (entries.length >= count) return entries;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return outbox.getChatOutboxMessages();
  }

  Future<ChatOutboxMessageEntry> queued() async => (await allQueued()).single;

  test(
    'a message goes into the outbox with its picked files as rows, in their order, for the attachments outbox worker',
    () async {
      await cubit.sendMessage('', files: [await picked('f1'), await picked('f2')]);

      final entry = await queued();
      expect(entry.content, '');
      expect(entry.attachments.map((f) => (f.id, f.position, f.kind, f.fileName)), [
        ('f1', 0, AttachmentKind.image, 'IMG_f1.JPG'),
        ('f2', 1, AttachmentKind.image, 'IMG_f2.JPG'),
      ]);
      expect(entry.attachments.first.sourcePath, files.relative('f1', 'source.jpg'));
      // Nothing is on the core yet: the worker of messages waits.
      expect((entry.filesReady, entry.filesInWork, entry.filesFailed), (false, false, false));
      expect((await files.getFiles()).map((f) => (f.kind, f.entryKey)), [
        (ConversationKind.chat, entry.idKey),
        (ConversationKind.chat, entry.idKey),
      ]);
    },
  );

  test('an answer carries files too', () async {
    final answered = ChatMessage(
      id: 5,
      idKey: 'm5',
      senderId: 'peer',
      chatId: 7,
      replyToId: null,
      forwardFromId: null,
      authorId: null,
      content: 'look',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      editedAt: null,
      deletedAt: null,
    );

    await cubit.sendReply('here', answered, files: [await picked('f1')]);

    final entry = await queued();
    expect((entry.replyToId, entry.content), (5, 'here'));
    expect(entry.attachments.single.id, 'f1');
  });

  test('a message thrown away while its files are on their way takes their rows and their copies with it', () async {
    await cubit.sendMessage('', files: [await picked('f1')]);
    final entry = await queued();
    await files.setStage('f1', OutboxAttachmentStage.uploading, 0.3);

    await cubit.discardMessage(entry);

    expect(await outbox.getChatOutboxMessages(), isEmpty);
    expect(await files.getFiles(), isEmpty);
    expect(Directory('$outboxPath/f1').existsSync(), isFalse);
  });

  test('Retry of a message that failed for a file lets its files go on, and Delete removes them', () async {
    await cubit.sendMessage('', files: [await picked('f1'), await picked('f2')]);
    final entry = await queued();
    await files.setUploaded('f1', 'core-1');
    await files.setFailure('f2', 'attempts_spent');
    await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('attachment_failed'));
    final failed = (await outbox.getChatOutboxMessages()).single;
    expect(failed.isFailed, isTrue);

    await cubit.retryFailed(ChatOutboxMessageFailure(failed));

    final retried = (await outbox.getChatOutboxMessages()).single;
    expect((retried.isFailed, retried.failureCode, retried.sendAttempts), (false, null, 0));
    expect(retried.attachments.map((f) => (f.attachmentId, f.failure)), [('core-1', null), (null, null)]);

    await cubit.discardFailed(ChatOutboxMessageFailure(retried));

    expect(await outbox.getChatOutboxMessages(), isEmpty);
    expect(Directory('$outboxPath/f2').existsSync(), isFalse);
  });

  ChatMessage stored(int id, {String content = '', List<MessageAttachment> attachments = const []}) => ChatMessage(
    id: id,
    idKey: 'm$id',
    senderId: 'peer',
    chatId: 3,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: content,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
    editedAt: null,
    deletedAt: null,
    attachments: attachments,
  );

  test('what was learned of a file at the pick goes into its row', () async {
    final voice = ComposeAttachment(
      id: 'v1',
      kind: AttachmentKind.voice,
      fileName: 'voice.m4a',
      sourcePath: await files.adoptPicked('v1', 'voice.m4a', Stream.value([1])),
      file: files.file(files.relative('v1', 'source.m4a')),
      size: 1,
      contentType: 'audio/mp4',
      durationMs: 4200,
      waveform: 'd2F2ZQ==',
    );

    await cubit.sendMessage('', files: [voice]);

    final row = (await queued()).attachments.single;
    expect(
      (row.kind, row.contentType, row.durationMs, row.waveform),
      (AttachmentKind.voice, 'audio/mp4', 4200, 'd2F2ZQ=='),
    );
  });

  test('more files than a message carries go as several messages, the text and the answer with the first', () async {
    const limits = AttachmentsInfo(kinds: ['image'], maxCount: 2);
    final picks = [
      for (final id in ['f1', 'f2', 'f3', 'f4', 'f5']) await picked(id),
    ];

    await cubit.sendReply(
      'all five',
      stored(5, content: 'send them'),
      files: picks,
      limits: limits,
    );

    final entries = await allQueued(3);
    expect(entries.map((e) => (e.content, e.replyToId, e.attachments.map((f) => '${f.id}:${f.position}').join(' '))), [
      ('all five', 5, 'f1:0 f2:1'),
      ('', null, 'f3:0 f4:1'),
      ('', null, 'f5:0'),
    ]);
    expect(entries.map((e) => e.idKey).toSet(), hasLength(3));
  });

  test('a message passed on names the attachments of the original and uploads nothing', () async {
    const video = MessageAttachment(
      id: 'core-9',
      position: 0,
      kindName: 'video',
      statusName: 'ready',
      fileName: 'clip.mp4',
      contentType: 'video/mp4',
      size: 1000,
      width: 720,
      height: 1280,
      durationMs: 9000,
      thumbnailWidth: 180,
      thumbnailHeight: 320,
    );

    await cubit.sendForward(stored(5, content: 'see', attachments: const [video]));

    final entry = await queued();
    expect((entry.content, entry.forwardFromId, entry.authorId), ('see', 3, 'peer'));
    final row = entry.attachments.single;
    expect(
      (row.attachmentId, row.sourcePath, row.kind, row.fileName),
      ('core-9', null, AttachmentKind.video, 'clip.mp4'),
    );
    expect(row.aspectRatio, 720 / 1280);
    // It is on the core already: the message waits for nothing, and the files worker finds no stage to run.
    expect(entry.filesReady, isTrue);
    final queue = await files.getFiles();
    expect(AttachmentsOutboxWorker.nextToPrepare(queue), isNull);
    expect(AttachmentsOutboxWorker.nextToUpload(queue), isNull);
  });

  test('a failed message is sent again as the user changed it: a file taken off, one added, the rest kept', () async {
    final first = await picked('f1');
    final second = await picked('f2');
    await cubit.sendMessage('three', files: [first, second, await picked('f3')]);
    final entry = await queued();
    await files.setUploaded('f1', 'core-1');
    await files.setFailure('f2', 'not_prepared');
    await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('attachment_failed'));
    final failed = (await outbox.getChatOutboxMessages()).single;

    // The failed file is taken off, a new one picked, and the kept ones change places.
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

    final changed = (await outbox.getChatOutboxMessages()).single;
    expect(
      (changed.idKey, changed.content, changed.isFailed, changed.failureCode, changed.sendAttempts),
      (failed.idKey, 'two and one', false, null, 0),
    );
    expect(changed.attachments.map((f) => (f.id, f.position, f.attachmentId, f.failure)), [
      ('f3', 0, null, null),
      // What is on the core already is not uploaded again.
      ('f1', 1, 'core-1', null),
      ('f4', 2, null, null),
    ]);
    // The file taken off is gone from the device; the kept ones are not.
    expect(Directory('$outboxPath/f2').existsSync(), isFalse);
    expect(Directory('$outboxPath/f1').existsSync(), isTrue);
    expect(Directory('$outboxPath/f4').existsSync(), isTrue);
  });

  test(
    'a failed message over a limit lowered since: the files that go as a further message keep their copies',
    () async {
      await cubit.sendMessage(
        'all',
        files: [
          for (final id in ['f1', 'f2', 'f3']) await picked(id),
        ],
      );
      final entry = await queued();
      await outbox.updateOutboxMessageSending(entry.incAttempt().toFailed('too_many_attachments'));
      final failed = await queued();

      // Sent again as it is, under a limit of two files a message.
      await cubit.resendChanged(
        failed,
        'all',
        files: [
          for (final row in failed.attachments)
            ComposeAttachment.takenBack(row, row.sourcePath!, files.file(row.sourcePath!)),
        ],
        limits: const AttachmentsInfo(kinds: ['image'], maxCount: 2),
      );

      final entries = (await allQueued())..sort((a, b) => b.content.compareTo(a.content));
      expect(entries.map((e) => e.attachments.map((f) => f.id).toList()), [
        ['f1', 'f2'],
        ['f3'],
      ]);
      for (final id in ['f1', 'f2', 'f3']) {
        expect(files.file(files.relative(id, 'source.jpg')).existsSync(), isTrue, reason: id);
      }
    },
  );
}
