import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drift/native.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/services/attachments_cleanup_worker.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../attachments_fixtures.dart';

class _Settings implements AttachmentsSettingsRepository {
  AttachmentsSettings value = const AttachmentsSettings();

  @override
  AttachmentsSettings getAttachmentsSettings() => value;

  @override
  Future<void> setAttachmentsSettings(AttachmentsSettings settings) async => value = settings;

  @override
  Future<void> clear() async => value = const AttachmentsSettings();
}

void main() {
  late AppDatabase db;
  late Directory root;
  late String outboxPath;
  late AttachmentsRepository cache;
  late AttachmentsOutboxRepository files;
  late ChatsOutboxRepository outbox;
  late _Settings settings;
  late AttachmentsCleanupWorker worker;

  AttachmentsCleanupWorker cleanup({Duration every = const Duration(hours: 1)}) {
    return AttachmentsCleanupWorker(cache, files, settings, every: every);
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    root = Directory.systemTemp.createTempSync('attachments_cleanup_worker_test_');
    outboxPath = '${root.path}/outbox';
    cache = attachmentsRepositoryAt('${root.path}/cache');
    files = AttachmentsOutboxRepository(
      appDatabase: db,
      apiClient: unreachableCore(),
      token: 'token',
      filesPath: outboxPath,
      attachmentsRepository: cache,
    );
    outbox = ChatsOutboxRepository(appDatabase: db);
    settings = _Settings();
    worker = cleanup();
  });

  tearDown(() async {
    worker.dispose();
    // Lets a pass under way end before the database closes under it.
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// A file in the cache, last used [ago].
  File cached(String name, {required Duration ago}) {
    final file = File('${root.path}/cache/$name')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(100, 1));
    file.setLastModifiedSync(DateTime.now().subtract(ago));
    return file;
  }

  /// A folder of the outbox, as a file of a message leaves one.
  Directory folder(String id) {
    final folder = Directory('$outboxPath/$id')..createSync(recursive: true);
    File('${folder.path}/source.jpg').writeAsBytesSync([1]);
    return folder;
  }

  Future<bool> eventually(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      if (condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return condition();
  }

  test('at its start it trims the cache by the user\'s period and the copies by their own', () async {
    settings.value = const AttachmentsSettings(keepDays: 30);
    final old = cached('old', ago: const Duration(days: 31));
    final recent = cached('recent', ago: const Duration(days: 29));
    final oldCopy = cached('.copies/a/Report.pdf', ago: const Duration(hours: 25));
    final newCopy = cached('.copies/b/Report.pdf', ago: const Duration(hours: 23));

    worker.init();

    expect(await eventually(() => !old.existsSync() && !oldCopy.existsSync()), isTrue);
    expect(oldCopy.parent.existsSync(), isFalse);
    expect(recent.existsSync(), isTrue);
    expect(newCopy.existsSync(), isTrue);
  });

  test('at its start it removes the folders of the outbox that nobody owns, and no other', () async {
    final orphan = folder('orphan');
    final ofRow = folder('f1');
    await outbox.upsertOutboxMessage(
      ChatOutboxMessageEntry(
        idKey: 'm1',
        content: '',
        participantId: 'peer',
        createdAt: DateTime.now(),
        attachments: [
          OutboxAttachment(
            id: 'f1',
            position: 0,
            kind: AttachmentKind.image,
            fileName: 'photo.jpg',
            sourcePath: 'f1/source.jpg',
            createdAt: DateTime(2026, 12, 17, 10),
          ),
        ],
      ),
    );
    // Picked and recorded in this run for a message still being written:
    // folders with no row yet.
    await files.adoptPicked('picked', 'photo.jpg', Stream.value([1, 2, 3]));
    files.voiceTarget('voice').createSync(recursive: true);

    worker.init();

    expect(await eventually(() => !orphan.existsSync()), isTrue);
    expect(ofRow.existsSync(), isTrue);
    expect(Directory('$outboxPath/picked').existsSync(), isTrue);
    expect(Directory('$outboxPath/voice').existsSync(), isTrue);
  });

  test('a folder is nobody\'s again once its file is removed, and a pass may run at any time', () async {
    await files.adoptPicked('picked', 'photo.jpg', Stream.value([1, 2, 3]));
    await files.removeFiles('picked');
    // What a failed removal would leave: the folder, and nothing that owns it.
    final left = folder('picked');

    await worker.pass();

    expect(left.existsSync(), isFalse);
  });

  test('it passes again by its period while it lives, and no more once disposed', () async {
    worker = cleanup(every: const Duration(milliseconds: 50))..init();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final later = folder('later');
    expect(await eventually(() => !later.existsSync()), isTrue);

    worker.dispose();
    final afterwards = folder('afterwards');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(afterwards.existsSync(), isTrue);
  });

  test('a cache that cannot be trimmed does not keep the outbox from being swept', () async {
    // A file where the folder of the cache should be: walking it fails.
    File('${root.path}/cache').writeAsBytesSync([1]);
    final orphan = folder('orphan');

    await worker.pass();

    expect(orphan.existsSync(), isFalse);
  });
}
