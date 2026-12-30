import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter_test/flutter_test.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/native.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shares.dart';
import 'package:webtrit_phone/features/messaging/services/outbox/attachments_outbox_worker.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_preparer.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../../../../mocks/fake_app_lifecycle.dart';
import '../../../../mocks/fake_connectivity_service.dart';
import '../../attachments_fixtures.dart';

/// Stands for the platform's work on a file: it writes a "compressed" file
/// and a thumbnail beside the source, as the real one does for a picture.
class _FakePreparer implements AttachmentPreparer {
  Object? failure;
  final prepared = <String>[];

  /// Runs inside [prepare] before anything is made, with what the worker
  /// handed over: a test holds the conversion here, reports progress, or
  /// answers the cancel as the real compressors do.
  Future<void> Function(String id, void Function(double progress)? onProgress, Future<void>? cancel)? during;

  /// How many conversions run at once now, and the most that ever did.
  var running = 0;
  var most = 0;

  /// The most bytes each file was told it may take, by the id of the file.
  final ceilings = <String, int?>{};

  @override
  Future<AttachmentFacts> inspect(AttachmentKind kind, File source) async => const AttachmentFacts();

  @override
  Future<bool> canConvertSound(File source) async => true;

  @override
  Future<File?> thumbnailOfPicture(File source, File target) async => null;

  @override
  Future<File?> thumbnailOfVideoLink(Uri link, File target) async => null;

  @override
  Future<File?> thumbnailOfVideo(File source, File target) async => null;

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
    final id = source.parent.path.split('/').last;
    prepared.add(source.path);
    ceilings[id] = target.ceiling;
    most = ++running > most ? running : most;
    try {
      await during?.call(id, onProgress, cancel);
    } finally {
      running--;
    }
    final failure = this.failure;
    if (failure != null) throw failure;
    // A sound for a message with a size is converted, as the real one does.
    if (kind == AttachmentKind.audio && target.ceiling != null) {
      final file = File('${folder.path}/prepared.m4a')..writeAsBytesSync(List.filled(100, 3));
      return PreparedAttachment(file: file, contentType: 'audio/mp4', extension: 'm4a');
    }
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
        attachmentsRepository: attachments,
      );

  Future<String> Function(OutboxAttachment file, void Function(double) progress, Future<void> cancel) answer;
  final uploads = <String>[];

  /// Every stage written to a row, in order: what the database was asked to
  /// do, which a poll of the row cannot count.
  final stages = <({String id, OutboxAttachmentStage stage, double? progress})>[];

  @override
  Future<bool> setStage(String id, OutboxAttachmentStage stage, double? progress) {
    stages.add((id: id, stage: stage, progress: progress));
    return super.setStage(id, stage, progress);
  }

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
  late FakeConnectivityService connectivity;
  late WhenReachable core;
  late FakeAppLifecycle lifecycle;
  late AttachmentsOutboxWorker worker;

  /// A worker over [limits] as the tests run it: short pauses, so that seven
  /// tries of an upload take no time.
  AttachmentsOutboxWorker workerOver(OutboxAttachmentLimits limits, {Duration retryPause = Duration.zero}) {
    return AttachmentsOutboxWorker(
      files,
      limits,
      core,
      lifecycle,
      preparer: preparer,
      pause: const Duration(milliseconds: 10),
      retryPause: retryPause,
    );
  }

  const chatLimits = OutboxAttachmentLimits(
    chat: AttachmentTarget(image: ImageEncoding(maxSide: 2048, quality: 80), video: VideoEncoding.fallback),
  );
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
    // A device with a network, as it mostly is.
    connectivity = FakeConnectivityService(initialConnected: true, initialResult: ConnectivityResult.wifi);
    // Asked again quickly while out of reach, so a test does not wait a minute.
    core = WhenReachable(check: connectivity.checkConnection, recheckEvery: const Duration(milliseconds: 20));
    lifecycle = FakeAppLifecycle();
    worker = workerOver(chatLimits);
    severe = [];
    logs = Logger.root.onRecord
        .where((r) => r.loggerName == 'AttachmentsOutboxWorker' && r.level >= Level.SEVERE)
        .listen(severe.add);
  });

  tearDown(() async {
    await logs.cancel();
    worker.dispose();
    core.dispose();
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

  test('a picked picture is prepared, then uploaded, and its row says each stage', () async {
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

  /// The progress written for [stage] of the file [id], the opening write
  /// (which says only that the stage began) left out.
  List<double> progressWritten(String id, OutboxAttachmentStage stage) => [
    for (final write in files.stages)
      if (write.id == id && write.stage == stage && (write.progress ?? 0) > 0) write.progress!,
  ];

  test('a hundred reports of an upload are at most twenty writes, and none says it is done', () async {
    await message('m1', [await picked('f1')]);
    final hold = Completer<void>();
    files.answer = (file, progress, _) async {
      for (var i = 1; i <= 100; i++) {
        progress(i / 100);
      }
      await hold.future;
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await row('f1')).progress != null && (await row('f1')).progress! > 0), isTrue);
    final written = progressWritten('f1', OutboxAttachmentStage.uploading);
    expect(written.length, inInclusiveRange(2, 20));
    // The row never says "done" before the core has answered.
    expect(written, everyElement(lessThanOrEqualTo(AttachmentsOutboxWorker.uploadProgressShownAtMost)));
    expect(written, orderedEquals([...written]..sort()));
    hold.complete();
    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
  });

  test('a hundred reports of a conversion are at most twenty writes under the preparing stage', () async {
    await message('m1', [await picked('f1')]);
    preparer.during = (id, onProgress, _) async {
      for (var i = 1; i <= 100; i++) {
        onProgress?.call(i / 100);
      }
    };
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    final written = progressWritten('f1', OutboxAttachmentStage.preparing);
    expect(written.length, inInclusiveRange(2, 20));
    expect(written, orderedEquals([...written]..sort()));
  });

  test('a file the core refuses fails for good with its code, and the rest of its message is left', () async {
    await message('m1', [await picked('f1'), await picked('f2', position: 1)]);
    // A later message: the worker uploads its file only once it has passed
    // the first message, so that upload, waited for, marks the moment to look
    // at what the worker left - rather than a pause and a hope.
    await message('m2', [await picked('g1', at: DateTime(2026, 12, 17, 11))]);
    files.answer = (file, _, _) async {
      if (file.id == 'f1') throw const AttachmentUploadRefused('attachment_too_large');
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await row('g1')).isUploaded), isTrue);
    expect((await row('f1')).isFailed, isTrue);
    expect((await row('f1')).failure, 'attachment_too_large');
    expect(files.uploads, ['f1', 'g1']);
    expect((await row('f2')).isUploaded, isFalse);
    final entry = (await outbox.getChatOutboxMessages()).firstWhere((e) => e.idKey == 'm1');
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
    expect((await row('f1')).failure, OutboxAttachment.attemptsSpentFailure);
    expect(severe.map((r) => r.message), [contains('upload.afterAttemptsExceeded')]);
  });

  test('an upload the connection takes away with no network costs nothing and goes once it is back', () async {
    // No network: the connectivity check says so without asking the core.
    connectivity
      ..setConnectivityResults([ConnectivityResult.none])
      ..setConnected(false);
    await message('m1', [await picked('f1')]);
    files.answer = (file, _, _) async => connectivity.currentConnectivityResult == ConnectivityResult.none
        ? throw const AttachmentUploadLost()
        : 'core-${file.id}';
    worker.init();

    expect(await eventually(() async => connectivity.checkCalls >= 5), isTrue);
    final waiting = await row('f1');
    expect((waiting.isFailed, waiting.attempts, waiting.stage), (false, 0, null));

    connectivity
      ..setConnectivityResults([ConnectivityResult.wifi])
      ..setConnected(true);

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect((await row('f1')).attempts, 0);
  });

  test(
    'while the core cannot be reached a lost upload costs nothing, and no other is begun until it answers',
    () async {
      // Wi-Fi with no way out, or a core that restarts: the system reports a
      // network, and the core does not answer.
      connectivity.setConnected(false);
      await message('m1', [await picked('f1', at: DateTime(2026, 12, 17, 10))]);
      await message('m2', [await picked('g1', at: DateTime(2026, 12, 17, 11))]);
      var reachable = false;
      files.answer = (file, _, _) async => reachable ? 'core-${file.id}' : throw const AttachmentUploadLost();
      worker.init();

      // The core is asked again and again, well past the seven tries a counted
      // failure has, and one upload was begun: the one that found it gone.
      expect(await eventually(() async => connectivity.checkCalls >= 10), isTrue);
      expect(files.uploads, ['f1']);
      for (final id in ['f1', 'g1']) {
        final waiting = await row(id);
        expect((waiting.isFailed, waiting.attempts, waiting.stage), (false, 0, null), reason: id);
      }

      reachable = true;
      connectivity.setConnected(true);

      expect(await eventually(() async => (await row('f1')).isUploaded && (await row('g1')).isUploaded), isTrue);
      expect(files.uploads, ['f1', 'f1', 'g1']);
      expect((await row('f1')).attempts, 0);
      expect(severe, isEmpty);
    },
  );

  test('a message thrown away while its upload waits for the core takes its files with it', () async {
    connectivity.setConnected(false);
    await message('m1', [await picked('f1')]);
    files.answer = (file, _, _) async => throw const AttachmentUploadLost();
    worker.init();
    expect(await eventually(() async => files.uploads.length == 1 && (await row('f1')).stage == null), isTrue);

    await outbox.deleteOutboxMessage('m1');

    expect(await eventually(() async => !Directory('$outboxPath/f1').existsSync()), isTrue);
    expect(files.uploads, hasLength(1));
    expect(severe, isEmpty);
  });

  test('a worker that goes while an upload waits for the core leaves the file as it is', () async {
    connectivity.setConnected(false);
    await message('m1', [await picked('f1')]);
    files.answer = (file, _, _) async => throw const AttachmentUploadLost();
    worker.init();
    expect(await eventually(() async => files.uploads.length == 1 && (await row('f1')).stage == null), isTrue);

    worker.dispose();
    core.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    final left = await row('f1');
    expect((left.isFailed, left.attempts, left.isPrepared), (false, 0, true));
    expect(Directory('$outboxPath/f1').existsSync(), isTrue);
    // A new worker over the same rows, as at the next start of the app.
    core = WhenReachable(check: connectivity.checkConnection, recheckEvery: const Duration(milliseconds: 20));
    worker = workerOver(chatLimits);
  });

  test('a connection that keeps going under a file while the core answers is counted', () async {
    await message('m1', [await picked('f1')]);
    files.answer = (file, _, _) async => throw const AttachmentUploadLost();
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect(files.uploads, hasLength(7));
    expect((await row('f1')).failure, OutboxAttachment.attemptsSpentFailure);
    // A bad network is no fault of the app: nothing is reported.
    expect(severe, isEmpty);
  });

  test('a file whose upload failed is left alone for a pause, and the file of a later message goes first', () async {
    worker = workerOver(chatLimits, retryPause: const Duration(milliseconds: 400));
    await message('m1', [await picked('f1', at: DateTime(2026, 12, 17, 10))]);
    await message('m2', [await picked('g1', at: DateTime(2026, 12, 17, 11))]);
    var failed = false;
    files.answer = (file, _, _) async {
      if (file.id == 'f1' && !failed) {
        failed = true;
        throw StateError('502');
      }
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect(files.uploads, ['f1', 'g1', 'f1']);
  });

  test('a core that takes no uploads for now is waited for as long as it asks, and nothing is counted', () async {
    await message('m1', [await picked('f1', at: DateTime(2026, 12, 17, 10))]);
    await message('m2', [await picked('g1', at: DateTime(2026, 12, 17, 11))]);
    var busy = 0;
    files.answer = (file, _, _) async {
      if (file.id == 'f1' && busy++ < 3) throw const AttachmentUploadBusy(Duration(milliseconds: 150));
      return 'core-${file.id}';
    };
    final watch = Stopwatch()..start();
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    // Three waits of the length asked, with the other file gone meanwhile.
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(450));
    expect(files.uploads, ['f1', 'g1', 'f1', 'f1', 'f1']);
    expect((await row('f1')).attempts, 0);
    expect(severe, isEmpty);
  });

  test('a file over the largest the core takes once made fails for its size and is not uploaded', () async {
    worker = workerOver(
      const OutboxAttachmentLimits(
        chat: AttachmentTarget(image: ImageEncoding(maxSide: 2048, quality: 80), video: VideoEncoding.fallback),
        // The fake preparer makes a picture of 100 bytes.
        chatMaxFileSize: 99,
      ),
    );
    await message('m1', [await picked('f1')]);
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect((await row('f1')).failure, kAttachmentTooLargeCode);
    expect(files.uploads, isEmpty);
  });

  test('a file of just the largest size the core takes goes', () async {
    worker = workerOver(
      const OutboxAttachmentLimits(
        chat: AttachmentTarget(image: ImageEncoding(maxSide: 2048, quality: 80), video: VideoEncoding.fallback),
        chatMaxFileSize: 100,
      ),
    );
    await message('m1', [await picked('f1')]);
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
  });

  test('a conversion that fails with the app put away is no verdict: the file is made again in front', () async {
    await message('m1', [await picked('f1')]);
    // The user leaves the app while the video is converted, and the system
    // takes the encoder from it: the converter gives up.
    preparer.during = (_, _, _) async => lifecycle.current = AppLifecycleState.paused;
    preparer.failure = const AttachmentNotPrepared('video_not_converted');
    worker.init();

    expect(await eventually(() async => preparer.prepared.length == 1 && (await row('f1')).stage == null), isTrue);
    // Away, nothing is tried again: it would end the same way.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(preparer.prepared, hasLength(1));
    final waiting = await row('f1');
    expect((waiting.isFailed, waiting.attempts, waiting.interruptions), (false, 0, 0));

    preparer
      ..during = null
      ..failure = null;
    lifecycle.current = AppLifecycleState.resumed;

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect(preparer.prepared, hasLength(2));
    expect(severe, isEmpty);
  });

  test('a conversion that fails in a passing way with the app put away is not counted either', () async {
    await message('m1', [await picked('f1')]);
    lifecycle.current = AppLifecycleState.paused;
    preparer.failure = StateError('the encoder was taken away');
    worker.init();

    expect(await eventually(() async => preparer.prepared.length == 1 && (await row('f1')).stage == null), isTrue);
    expect((await row('f1')).attempts, 0);

    preparer.failure = null;
    lifecycle.current = AppLifecycleState.resumed;

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
  });

  test('a picture that cannot be prepared fails for good and is not uploaded', () async {
    await message('m1', [await picked('f1')]);
    preparer.failure = const AttachmentNotPrepared('not_decoded');
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect((await row('f1')).failure, OutboxAttachment.notPreparedFailure);
    expect(files.uploads, isEmpty);
  });

  test('a file whose source is gone fails for good', () async {
    final file = await picked('f1');
    await message('m1', [file]);
    files.file(file.sourcePath!).deleteSync();
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect((await row('f1')).failure, OutboxAttachment.sourceMissingFailure);
    expect(preparer.prepared, isEmpty);
  });

  test('a prepared file that is gone sends its row back to be prepared, and it is prepared again', () async {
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

  test('a stage that was running when the app died begins again from its row', () async {
    await message('m1', [await picked('f1')]);
    await files.setStage('f1', OutboxAttachmentStage.uploading, 0.4);
    expect((await outbox.getChatOutboxMessages()).single.filesInWork, isTrue);
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect((await row('f1')).stage, isNull);
  });

  test('a conversion the app ended in is counted at the next start, and the third one gives the file up', () async {
    await message('m1', [await picked('f1')]);
    // A conversion that does not answer and is not cancelled: what a crash of
    // the process inside the converter leaves, as far as a row can tell.
    final held = Completer<void>();
    preparer.during = (_, _, _) => held.future;

    AttachmentsOutboxWorker start() => workerOver(chatLimits)..init();

    for (var ended = 0; ended < AttachmentsOutboxWorker.interruptionsLimit; ended++) {
      final dying = start();
      expect(await eventually(() async => (await row('f1')).stage == OutboxAttachmentStage.preparing), isTrue);
      // Counted when the next run starts, not while this one lives.
      expect((await row('f1')).interruptions, ended);
      dying.dispose();
    }
    expect(preparer.running, AttachmentsOutboxWorker.interruptionsLimit);

    // The next start: the file is given up with no conversion, and the app lives.
    worker.init();
    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect((await row('f1')).failure, OutboxAttachment.attemptsSpentFailure);
    expect((await row('f1')).interruptions, AttachmentsOutboxWorker.interruptionsLimit);
    expect((await row('f1')).attempts, 0);
    expect(preparer.running, AttachmentsOutboxWorker.interruptionsLimit);
    expect(files.uploads, isEmpty);

    // The held conversions end before the database closes: each of them
    // still watches its row once a second.
    held.complete();
    expect(await eventually(() async => preparer.running == 0), isTrue);
  });

  test('a conversion that works after the app ended in it forgets the count, and an upload is never counted', () async {
    await message('m1', [await picked('f1')]);
    await files.setStage('f1', OutboxAttachmentStage.preparing, 0.4);
    await files.clearStages();
    expect((await row('f1')).interruptions, 1);

    // The app ends in the upload of the same file: nothing more is counted.
    await files.setStage('f1', OutboxAttachmentStage.uploading, 0.4);
    worker.init();

    expect(await eventually(() async => (await row('f1')).isUploaded), isTrue);
    expect((await row('f1')).interruptions, 0);
  });

  test('a stage left by a killed app is cleared even on a message no loop will take', () async {
    // One file failed; its sibling was being uploaded when the app died. No
    // loop takes a file of a message with a failed file, so only the start
    // can clear the sibling's mark - else the message reads as still sending
    // for good, and the message worker never fails it.
    await message('m1', [await picked('f1'), await picked('f2', position: 1)]);
    await files.setFailure('f1', OutboxAttachment.notPreparedFailure);
    await files.setStage('f2', OutboxAttachmentStage.uploading, 0.4);
    expect((await outbox.getChatOutboxMessages()).single.filesInWork, isTrue);
    worker.init();

    expect(await eventually(() async => (await row('f2')).stage == null), isTrue);
    expect((await row('f2')).progress, isNull);
    final entry = (await outbox.getChatOutboxMessages()).single;
    expect(entry.filesInWork, isFalse);
    expect(entry.filesFailed, isTrue);
    expect(files.uploads, isEmpty);
    expect(preparer.prepared, isEmpty);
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

  test('a message deleted during a conversion cuts it and leaves no folder', () async {
    await message('m1', [await picked('f1')]);
    final cut = Completer<void>();
    // As the real compressors do: the conversion runs until it is told to
    // stop, and then ends with a cancel.
    preparer.during = (id, _, cancel) async {
      await cancel;
      cut.complete();
      throw const AttachmentPreparingCancelled();
    };
    worker.init();

    expect(await eventually(() async => (await row('f1')).stage == OutboxAttachmentStage.preparing), isTrue);
    // What the cubit does when the user deletes the message.
    await outbox.deleteOutboxMessage('m1');
    await files.removeFiles('f1');

    await cut.future.timeout(const Duration(seconds: 3));
    expect(await eventually(() async => !Directory('$outboxPath/f1').existsSync()), isTrue);
    expect(await files.getFiles(), isEmpty);
    expect(severe, isEmpty);
  });

  test('a conversion that ends after its message was deleted leaves no folder', () async {
    await message('m1', [await picked('f1')]);
    // A conversion that never looks at the cancel: the message goes, and the
    // file is made all the same, into a folder nobody will remove.
    preparer.during = (id, _, _) => outbox.deleteOutboxMessage('m1');
    worker.init();

    expect(await eventually(() async => preparer.prepared.isNotEmpty), isTrue);
    expect(await eventually(() async => !Directory('$outboxPath/f1').existsSync()), isTrue);
    expect(await files.getFiles(), isEmpty);
    expect(files.uploads, isEmpty);
    expect(severe, isEmpty);
  });

  test('an upload that ends after its message was deleted leaves no folder', () async {
    await message('m1', [await picked('f1')]);
    files.answer = (file, _, _) async {
      await outbox.deleteOutboxMessage('m1');
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => files.uploads.isNotEmpty), isTrue);
    expect(await eventually(() async => !Directory('$outboxPath/f1').existsSync()), isTrue);
    expect(await files.getFiles(), isEmpty);
    expect(severe, isEmpty);
  });

  test('a file is prepared while the one before it uploads, and never two of either', () async {
    await message('a', [await picked('fa', at: DateTime(2026, 12, 17, 10))]);
    await message('b', [await picked('fb', at: DateTime(2026, 12, 17, 11))]);
    await message('c', [await picked('fc', at: DateTime(2026, 12, 17, 12))]);
    // Each conversion takes a while, so two at once would overlap.
    preparer.during = (id, _, _) => Future<void>.delayed(const Duration(milliseconds: 20));
    final release = Completer<void>();
    files.answer = (file, _, _) async {
      if (file.id == 'fa') await release.future;
      return 'core-${file.id}';
    };
    worker.init();

    expect(await eventually(() async => (await row('fc')).isPrepared), isTrue);
    expect((await row('fa')).stage, OutboxAttachmentStage.uploading);
    expect((await row('fb')).isUploaded, isFalse);
    release.complete();

    expect(await eventually(() async => (await files.getFiles()).every((f) => f.file.isUploaded)), isTrue);
    expect(files.uploads, ['fa', 'fb', 'fc']);
    expect(preparer.most, 1);
  });

  test('a conversion that keeps failing for a passing reason is counted and fails after seven tries', () async {
    await message('m1', [await picked('f1')]);
    preparer.failure = StateError('codec busy');
    worker.init();

    expect(await eventually(() async => (await row('f1')).isFailed), isTrue);
    expect(preparer.prepared, hasLength(7));
    expect((await row('f1')).failure, OutboxAttachment.attemptsSpentFailure);
    expect(files.uploads, isEmpty);
    expect(severe.map((r) => r.message), [contains('prepare.afterAttemptsExceeded')]);
  });

  group('where a message has a size', () {
    late SmsOutboxRepository smsOutbox;
    late GroupMmsOutboxRepository groupOutbox;

    setUp(() {
      smsOutbox = SmsOutboxRepository(appDatabase: db);
      groupOutbox = GroupMmsOutboxRepository(appDatabase: db);
      worker = workerOver(
        const OutboxAttachmentLimits(
          chat: AttachmentTarget(image: ImageEncoding.fallback, video: VideoEncoding.fallback),
          sms: AttachmentsInfo(maxMessageSize: 100000, tollFreeMaxMessageSize: 40000),
          groupMms: AttachmentsInfo(maxMessageSize: 90000, tollFreeMaxMessageSize: 30000),
        ),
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

    test('a group message from a toll-free number has the size the core sets for such a sender', () async {
      Future<void> group(String key, String from, OutboxAttachment file) => groupOutbox.upsertOutboxMessage(
        GroupMmsOutboxMessageEntry(
          idKey: key,
          fromPhoneNumber: from,
          toPhoneNumbers: const ['+12025550198', '+12025550199'],
          content: '',
          createdAt: DateTime.now(),
          attachments: [file],
        ),
      );
      await group('g1', '+18005550101', await picked('p1'));
      await group('g2', '+12025550101', await picked('p2'));
      worker.init();

      expect(await eventually(() async => (await files.getFiles()).every((f) => f.file.isUploaded)), isTrue);
      // The group's own sizes, not the SMS ones.
      expect(preparer.ceilings['p1'], 30000);
      expect(preparer.ceilings['p2'], 90000);
    });

    test('a converted sound goes under its picked name with the extension of what it now is', () async {
      final source = File('${root.path}/picked_song.mp3')..writeAsBytesSync(List.filled(1000, 7));
      await sms('m1', [
        OutboxAttachment(
          id: 'song',
          position: 0,
          kind: AttachmentKind.audio,
          fileName: 'song.mp3',
          contentType: 'audio/mpeg',
          sourcePath: await files.adoptPicked('song', 'song.mp3', source.openRead()),
          createdAt: DateTime(2026, 12, 17, 10),
        ),
      ]);
      worker.init();

      expect(await eventually(() async => (await row('song')).isUploaded), isTrue);
      final file = await row('song');
      expect(file.fileName, 'song.m4a');
      expect(file.contentType, 'audio/mp4');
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
      expect((await row('f1')).failure, OutboxAttachment.notConvertedFailure);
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

    test('the oldest that waits for the stage', () {
      final queue = [
        file('a', 'm1', prepared: 'a/prepared.jpg', attachmentId: 'core-a'),
        file('b', 'm1', prepared: 'b/prepared.jpg'),
        file('c', 'm2'),
        file('d', 'm2'),
      ];

      expect(AttachmentsOutboxWorker.nextToPrepare(queue)?.file.id, 'c');
      expect(AttachmentsOutboxWorker.nextToUpload(queue)?.file.id, 'b');
    });

    test('not a file left alone for now: the next one that waits goes', () {
      final queue = [file('a', 'm1', prepared: 'a/prepared.jpg'), file('b', 'm2', prepared: 'b/prepared.jpg')];

      expect(AttachmentsOutboxWorker.nextToUpload(queue, resting: (id) => id == 'a')?.file.id, 'b');
      expect(AttachmentsOutboxWorker.nextToUpload(queue, resting: (id) => true), isNull);
    });

    test('none of a message a file of which has failed', () {
      final queue = [file('a', 'm1', failure: 'not_prepared'), file('b', 'm1'), file('c', 'm2')];

      expect(AttachmentsOutboxWorker.nextToPrepare(queue)?.file.id, 'c');
      expect(AttachmentsOutboxWorker.nextToUpload(queue), isNull);
    });
  });
}
