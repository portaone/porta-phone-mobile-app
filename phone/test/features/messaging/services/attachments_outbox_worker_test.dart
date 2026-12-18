import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/services/attachment_preparer.dart';
import 'package:webtrit_phone/features/messaging/services/attachments_outbox_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../attachments_fixtures.dart';

/// Stands for the platform's work on a file: it writes a "compressed" file
/// and a thumbnail beside the source, as the real one does for a picture.
class _FakePreparer implements AttachmentPreparer {
  Object? failure;
  final prepared = <String>[];

  /// The most bytes each file was told it may take, by the id of the file.
  final ceilings = <String, int?>{};

  @override
  Future<AttachmentFacts> inspect(AttachmentKind kind, File source) async => const AttachmentFacts();

  @override
  Future<bool> canConvertSound(File source) async => true;

  @override
  Future<PreparedAttachment> prepare(
    AttachmentKind kind,
    File source,
    Directory folder, {
    required AttachmentTarget target,
    String? contentType,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  }) async {
    prepared.add(source.path);
    ceilings[source.parent.path.split('/').last] = target.ceiling;
    final failure = this.failure;
    if (failure != null) throw failure;
    // What goes as it is, is the source itself.
    if (kind != AttachmentKind.image) return PreparedAttachment(file: source, contentType: contentType ?? 'x');
    final file = File('${folder.path}/prepared.jpg')..writeAsBytesSync(List.filled(100, 1));
    final thumbnail = File('${folder.path}/thumbnail.jpg')..writeAsBytesSync(List.filled(10, 2));
    return PreparedAttachment(
      file: file,
      contentType: 'image/jpeg',
      width: target.image.maxSide,
      height: 1536,
      thumbnail: thumbnail,
      thumbnailWidth: 320,
      thumbnailHeight: 240,
    );
  }
}

/// The attachments of unsent messages over a real database and real files,
/// with a core that answers each upload by [answer].
class _Files extends AttachmentsOutboxRepository {
  _Files(AppDatabase db, String filesPath, AttachmentsRepository attachments, this.answer)
    : super(
        appDatabase: db,
        apiClient: unreachableCore(),
        token: 'token',
        filesPath: filesPath,
        attachments: attachments,
      );

  Future<String> Function(OutboxAttachment file, void Function(double) progress, Future<void> cancel) answer;
  final uploads = <String>[];

  @override
  Future<String> upload(
    OutboxAttachment file, {
    required File prepared,
    File? thumbnail,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  }) {
    uploads.add(file.id);
    return answer(file, onProgress ?? (_) {}, cancel ?? Completer<void>().future);
  }
}

void main() {
  late AppDatabase db;
  late Directory root;
  late String outboxPath;
  late AttachmentsRepository attachments;
  late _Files files;
  late ChatsOutboxRepository outbox;
  late _FakePreparer preparer;
  late AttachmentsOutboxWorker worker;
  late List<LogRecord> severe;
  late StreamSubscription<LogRecord> logs;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    root = Directory.systemTemp.createTempSync('outbox_files_worker_test_');
    outboxPath = '${root.path}/outbox';
    attachments = attachmentsRepositoryAt('${root.path}/cache');
    files = _Files(db, outboxPath, attachments, (file, _, _) async => 'core-${file.id}');
    outbox = ChatsOutboxRepository(appDatabase: db);
    preparer = _FakePreparer();
    worker = AttachmentsOutboxWorker(
      files,
      const AttachmentsOutboxTargets(
        chat: AttachmentTarget(image: ImageEncoding(maxSide: 2048, quality: 80), video: VideoEncoding.fallback),
      ),
      preparer: preparer,
      pause: const Duration(milliseconds: 10),
    );
    severe = [];
    logs = Logger.root.onRecord
        .where((r) => r.loggerName == 'AttachmentsOutboxWorker' && r.level >= Level.SEVERE)
        .listen(severe.add);
  });

  tearDown(() async {
    await logs.cancel();
    worker.dispose();
    // Lets a pass under way end before the database closes under it.
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// A picked picture: the app's copy in its folder and its row-to-be.
  Future<OutboxAttachment> picked(String id, {int position = 0, DateTime? at}) async {
    final source = File('${root.path}/picked_$id.jpg')..writeAsBytesSync(List.filled(1000, 7));
    return OutboxAttachment(
      id: id,
      position: position,
      kind: AttachmentKind.image,
      fileName: 'photo_$id.jpg',
      sourcePath: await files.adoptPicked(id, 'picked_$id.jpg', source.openRead()),
      createdAt: at ?? DateTime(2026, 12, 17, 10),
    );
  }

  Future<void> message(String key, List<OutboxAttachment> attachments) {
    return outbox.upsertOutboxMessage(
      ChatOutboxMessageEntry(
        idKey: key,
        content: '',
        participantId: 'peer',
        createdAt: DateTime.now(),
        attachments: attachments,
      ),
    );
  }

  Future<OutboxAttachment> row(String id) async => (await files.getFiles()).firstWhere((f) => f.file.id == id).file;

  Future<bool> eventually(Future<bool> Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      if (await condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return condition();
  }

  test('a picked picture is prepared, then uploaded, and its row says each step', () async {
    await message('m1', [await picked('f1')]);
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    final file = await row('f1');
    expect(file.attachmentId, 'core-f1');
    expect(file.preparedPath, files.relative('f1', 'prepared.jpg'));
    expect(file.thumbnailPath, files.relative('f1', 'thumbnail.jpg'));
    expect(file.contentType, 'image/jpeg');
    expect(file.size, 100);
    expect((file.width, file.height), (2048, 1536));
    expect((file.thumbnailWidth, file.thumbnailHeight), (320, 240));
    expect(file.stage, isNull);
    expect(file.progress, isNull);
    expect(file.isFailed, isFalse);
    // Its entry reads as ready to be sent.
    expect((await outbox.getChatOutboxMessages()).single.filesReady, isTrue);
  });

  test('files go one at a time, the oldest message first and each message in its order', () async {
    await message('later', [await picked('c', at: DateTime(2026, 12, 17, 11))]);
    await message('first', [
      await picked('b', position: 1, at: DateTime(2026, 12, 17, 10)),
      await picked('a', position: 0, at: DateTime(2026, 12, 17, 10)),
    ]);
    var running = 0;
    var most = 0;
    files.answer = (file, _, _) async {
      most = ++running > most ? running : most;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      running--;
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await files.getFiles()).every((f) => f.file.isUploaded)), isTrue);
    expect(files.uploads, ['a', 'b', 'c']);
    expect(most, 1);
  });

  test('the progress of an upload is written to the row, and seldom', () async {
    await message('m1', [await picked('f1')]);
    final seen = <double?>[];
    final hold = Completer<void>();
    files.answer = (file, progress, _) async {
      for (var i = 1; i <= 100; i++) {
        progress(i / 100);
      }
      await hold.future;
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await row('f1')).stage == OutboxAttachmentStage.uploading), isTrue);
    expect(
      await eventually(() async {
        seen.add((await row('f1')).progress);
        // The row never says "done" before the core has answered.
        return seen.last == AttachmentsOutboxWorker.uploadProgressCeiling;
      }),
      isTrue,
    );
    // A hundred reports became a write each five hundredths at most.
    expect(seen.whereType<double>().toSet().length, lessThanOrEqualTo(21));
    hold.complete();
    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
  });

  test('a file the core refuses fails for good with its code, and the rest of its message is left', () async {
    await message('m1', [await picked('f1'), await picked('f2', position: 1)]);
    files.answer = (file, _, _) async => throw const AttachmentUploadRefused('attachment_too_large');
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect((await row('f1')).failure, 'attachment_too_large');
    expect(files.uploads, ['f1']);
    expect((await row('f2')).isUploaded, isFalse);
    final entry = (await outbox.getChatOutboxMessages()).single;
    expect(entry.filesFailed, isTrue);
    expect(entry.filesInWork, isFalse);
    expect(severe, isEmpty);
  });

  test('a failed file of one message does not hold the files of another', () async {
    await message('bad', [await picked('f1', at: DateTime(2026, 12, 17, 10))]);
    await message('good', [await picked('f2', at: DateTime(2026, 12, 17, 11))]);
    files.answer = (file, _, _) async =>
        file.id == 'f1' ? throw const AttachmentUploadRefused('invalid_thumbnail') : 'core-${file.id}';
    worker.init();

    expect(await eventually(() async => (await row('f2')).isUploaded), isTrue);
    expect((await row('f1')).failure, 'invalid_thumbnail');
  });

  test('an upload that keeps failing for a passing reason is counted and fails after seven tries', () async {
    await message('m1', [await picked('f1')]);
    files.answer = (file, _, _) async => throw StateError('503');
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect(files.uploads, hasLength(7));
    expect((await row('f1')).failure, AttachmentsOutboxWorker.attemptsSpentFailure);
    expect(severe.map((r) => r.message), [contains('upload.afterAttemptsExceeded')]);
  });

  test('an upload the connection takes away costs nothing and goes once the connection is back', () async {
    await message('m1', [await picked('f1')]);
    var lost = 0;
    files.answer = (file, _, _) async => lost++ < 9 ? throw const AttachmentUploadLost() : 'core-${file.id}';
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect(files.uploads, hasLength(10));
    expect((await row('f1')).attempts, 0);
  });

  test('a picture that cannot be prepared fails for good and is not uploaded', () async {
    await message('m1', [await picked('f1')]);
    preparer.failure = const AttachmentNotPrepared('not_decoded');
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect((await row('f1')).failure, AttachmentsOutboxWorker.notPreparedFailure);
    expect(files.uploads, isEmpty);
  });

  test('a file whose source is gone fails for good', () async {
    final file = await picked('f1');
    await message('m1', [file]);
    files.file(file.sourcePath!).deleteSync();
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect((await row('f1')).failure, AttachmentsOutboxWorker.sourceMissingFailure);
    expect(preparer.prepared, isEmpty);
  });

  test('a prepared file that is gone sends its row back a step, and it is prepared again', () async {
    await message('m1', [await picked('f1')]);
    var first = true;
    files.answer = (file, _, _) async {
      if (first) {
        first = false;
        // The OS or the user removed the prepared file between two tries.
        files.file(file.preparedPath!).deleteSync();
        throw StateError('503');
      }
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect(preparer.prepared, hasLength(2));
  });

  test('a step that was running when the app died begins again from its row', () async {
    await message('m1', [await picked('f1')]);
    await files.setStage('f1', OutboxAttachmentStage.uploading, 0.4);
    final entry = (await outbox.getChatOutboxMessages()).single;
    expect(entry.filesInWork, isTrue);

    final seen = Completer<OutboxAttachment>();
    preparer = _FakePreparer();
    files.answer = (file, _, _) async {
      if (!seen.isCompleted) seen.complete(file);
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect((await row('f1')).stage, isNull);
  });

  test('a message deleted during an upload cuts the upload and takes its files with it', () async {
    await message('m1', [await picked('f1')]);
    final cut = Completer<void>();
    files.answer = (file, progress, cancel) async {
      // The user throws the message away while the file is on its way.
      await outbox.deleteOutboxMessage('m1');
      progress(0.5);
      await cancel;
      cut.complete();
      throw const AttachmentUploadCancelled();
    };
    worker.init();

    await cut.future.timeout(const Duration(seconds: 5));
    expect(await eventually(() async => !Directory('$outboxPath/f1').existsSync()), isTrue);
    expect(await files.getFiles(), isEmpty);
    expect(severe, isEmpty);
  });

  test('an upload whose bytes are all handed over is cut too, once its message is deleted', () async {
    await message('m1', [await picked('f1')]);
    final cut = Completer<void>();
    files.answer = (file, progress, cancel) async {
      // A small file: the last byte went long before the core answers, and
      // no further progress is told.
      progress(1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await outbox.deleteOutboxMessage('m1');
      await cancel;
      cut.complete();
      throw const AttachmentUploadCancelled();
    };
    worker.init();

    await cut.future.timeout(const Duration(seconds: 5));
    expect(await eventually(() async => !Directory('$outboxPath/f1').existsSync()), isTrue);
    expect(severe, isEmpty);
  });

  test('at its first start the worker removes the folders no row names', () async {
    await message('m1', [await picked('f1')]);
    final orphan = Directory('$outboxPath/orphan')..createSync(recursive: true);
    File('${orphan.path}/source.jpg').writeAsBytesSync([1]);
    worker.init();

    expect(await eventually(() async => !orphan.existsSync()), isTrue);
    expect(Directory('$outboxPath/f1').existsSync(), isTrue);
  });

  group('where a message has a size', () {
    late SmsOutboxRepository smsOutbox;

    setUp(() {
      smsOutbox = SmsOutboxRepository(appDatabase: db);
      worker = AttachmentsOutboxWorker(
        files,
        const AttachmentsOutboxTargets(
          chat: AttachmentTarget(image: ImageEncoding.fallback, video: VideoEncoding.fallback),
          sms: AttachmentsInfo(maxMessageSize: 100000, tollFreeMaxMessageSize: 40000),
        ),
        preparer: preparer,
        pause: const Duration(milliseconds: 10),
      );
    });

    Future<void> sms(String key, List<OutboxAttachment> attachments, {String from = '+12025550101'}) {
      return smsOutbox.upsertOutboxMessage(
        SmsOutboxMessageEntry(
          idKey: key,
          fromPhoneNumber: from,
          toPhoneNumber: '+12025550199',
          content: '',
          createdAt: DateTime.now(),
          attachments: attachments,
        ),
      );
    }

    Future<OutboxAttachment> document(String id, int size, {required int position}) async {
      final source = File('${root.path}/picked_$id.pdf')..writeAsBytesSync(List.filled(size, 7));
      return OutboxAttachment(
        id: id,
        position: position,
        kind: AttachmentKind.document,
        fileName: '$id.pdf',
        sourcePath: await files.adoptPicked(id, '$id.pdf', source.openRead()),
        createdAt: DateTime(2026, 12, 17, 10),
      );
    }

    test('each file is told its part of it, counted from the other files as they stand', () async {
      await sms('m1', [
        await document('doc', 300, position: 0),
        await picked('p1', position: 1),
        await picked('p2', position: 2),
      ]);
      worker.init();

      expect(await eventually(() async => (await files.getFiles()).every((f) => f.file.isUploaded)), isTrue);
      // What goes as it is takes its own size and no more.
      expect(preparer.ceilings['doc'], 300);
      // The first picture: its floor (its own 1000 bytes) and half of what is
      // over the floors, the document taken off: 1000 + (100000 - 300 - 2000) / 2.
      expect(preparer.ceilings['p1'], 49850);
      // The second has what the first left: it was made in 100 bytes.
      expect(preparer.ceilings['p2'], 100000 - 300 - 100);
    });

    test('a message from a toll-free number has the size the core sets for such a sender', () async {
      await sms('m1', [await picked('p1')], from: '+18005550101');
      await sms('m2', [await picked('p2')]);
      worker.init();

      expect(await eventually(() async => (await files.getFiles()).every((f) => f.file.isUploaded)), isTrue);
      // The only file of its message is given the whole of it.
      expect(preparer.ceilings['p1'], 40000);
      expect(preparer.ceilings['p2'], 100000);
    });

    test('a file of a chat is told no ceiling', () async {
      await message('m1', [await picked('f1')]);
      worker.init();

      expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
      expect(preparer.ceilings, {'f1': null});
    });

    test('a sound the device read and then could not convert fails with a reason of its own', () async {
      await sms('m1', [await picked('f1')]);
      preparer.failure = AttachmentNotPrepared.notConverted;
      worker.init();

      expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
      expect((await row('f1')).failure, AttachmentsOutboxWorker.notConvertedFailure);
      // Not for its size: the message fails as one a file of which could not be sent.
      expect((await smsOutbox.getOutboxMessages()).single.filesTooLarge, isFalse);
    });

    test('a file that cannot be made to fit fails for its size, said apart from one that cannot be read', () async {
      await sms('m1', [await picked('f1')]);
      preparer.failure = AttachmentNotPrepared.tooLarge;
      worker.init();

      expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
      expect((await row('f1')).failure, OutboxAttachment.tooLargeFailure);
      expect((await smsOutbox.getOutboxMessages()).single.filesTooLarge, isTrue);
      expect(files.uploads, isEmpty);
    });
  });

  group('the part of a message a file may take', () {
    const photo = (floor: 40000, weight: 1);
    const video = (floor: 150000, weight: 4);

    test('is what a file asks, by its kind', () {
      expect(AttachmentsOutboxTargets.claimOf(AttachmentKind.image, size: 4000000), (
        floor: ImageEncoding.reserveBytes,
        weight: 1,
      ));
      expect(AttachmentsOutboxTargets.claimOf(AttachmentKind.video, size: 9000000, durationMs: 10000), (
        floor: VideoEncoding.leastBytes(10000),
        weight: 4,
      ));
      expect(AttachmentsOutboxTargets.claimOf(AttachmentKind.audio, size: 2400000, durationMs: 60000), (
        floor: AudioEncoding.leastBytes(60000),
        weight: 2,
      ));
      // What goes as it is asks its own size and nothing over it: a voice
      // message, recorded in the form it is sent in, among it.
      expect(AttachmentsOutboxTargets.claimOf(AttachmentKind.document, size: 300), (floor: 300, weight: 0));
      expect(AttachmentsOutboxTargets.claimOf(AttachmentKind.voice, size: 66000, durationMs: 15000), (
        floor: 66000,
        weight: 0,
      ));
      expect(AttachmentsOutboxTargets.claimOf(AttachmentKind.image, size: 300000, contentType: 'image/gif'), (
        floor: 300000,
        weight: 0,
      ));
    });

    test('is the whole message for a file alone in it', () {
      expect(AttachmentsOutboxTargets.ceilingOf(500000, settled: 0, own: photo), 500000);
    });

    test('is its floor and its weight of what the message has over the floors', () {
      // Two photos: half each.
      expect(AttachmentsOutboxTargets.ceilingOf(500000, settled: 0, own: photo, waiting: [photo]), 250000);
      // A video beside two photos: four parts of six of the 270000 over the floors.
      expect(
        AttachmentsOutboxTargets.ceilingOf(500000, settled: 0, own: video, waiting: [photo, photo]),
        150000 + 270000 * 4 ~/ 6,
      );
      expect(
        AttachmentsOutboxTargets.ceilingOf(500000, settled: 0, own: photo, waiting: [video, photo]),
        40000 + 270000 ~/ 6,
      );
    });

    test('leaves every file still to be made its floor, and gives the last one all that is left', () {
      // Ten photos: the first may take its part, and the nine after keep theirs.
      final first = AttachmentsOutboxTargets.ceilingOf(500000, settled: 0, own: photo, waiting: List.filled(9, photo));
      expect(first, 40000 + 100000 ~/ 10);
      // The last, the nine before made in 30000 each.
      expect(AttachmentsOutboxTargets.ceilingOf(500000, settled: 270000, own: photo), 230000);
    });

    test('is its part of what there is when the message cannot hold even the floors', () {
      expect(AttachmentsOutboxTargets.ceilingOf(100000, settled: 0, own: video, waiting: [photo, photo]), 65217);
      expect(AttachmentsOutboxTargets.ceilingOf(100000, settled: 200000, own: photo), 0);
      // What goes as it is then gets less than it is, and fails for its size.
      expect(
        AttachmentsOutboxTargets.ceilingOf(100000, settled: 90000, own: (floor: 20000, weight: 0)),
        lessThan(20000),
      );
    });
  });

  group('which file a loop takes', () {
    OutboxFile file(String id, String entry, {String? prepared, String? attachmentId, String? failure}) => OutboxFile(
      file: OutboxAttachment(
        id: id,
        position: 0,
        kind: AttachmentKind.image,
        sourcePath: '$id/source.jpg',
        preparedPath: prepared,
        attachmentId: attachmentId,
        failure: failure,
        createdAt: DateTime(2026),
      ),
      kind: ConversationKind.chat,
      entryKey: entry,
    );

    test('the oldest that waits for the step', () {
      final queue = [
        file('a', 'm1', prepared: 'a/prepared.jpg', attachmentId: 'core-a'),
        file('b', 'm1', prepared: 'b/prepared.jpg'),
        file('c', 'm2'),
        file('d', 'm2'),
      ];

      expect(AttachmentsOutboxWorker.nextToPrepare(queue)?.file.id, 'c');
      expect(AttachmentsOutboxWorker.nextToUpload(queue)?.file.id, 'b');
    });

    test('none of a message a file of which has failed', () {
      final queue = [file('a', 'm1', failure: 'not_prepared'), file('b', 'm1'), file('c', 'm2')];

      expect(AttachmentsOutboxWorker.nextToPrepare(queue)?.file.id, 'c');
      expect(AttachmentsOutboxWorker.nextToUpload(queue), isNull);
    });
  });
}
