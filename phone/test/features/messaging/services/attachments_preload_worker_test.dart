import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:clock/clock.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/services/attachments_preload_worker.dart';
import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

import '../../../mocks/fake_connectivity_service.dart';

const _mb = AttachmentsSettings.megabyte;

class _Settings implements AttachmentsSettingsRepository {
  AttachmentsSettings value = const AttachmentsSettings();

  @override
  AttachmentsSettings getAttachmentsSettings() => value;

  @override
  Future<void> setAttachmentsSettings(AttachmentsSettings settings) async => value = settings;

  @override
  Future<void> clear() async => value = const AttachmentsSettings();
}

const _us = '+12025550101';
const _a = '+12025550102';
const _b = '+12025550103';

/// A player cache that opens and notes whose head was asked for; it gives no
/// bytes, so the fetch of a head ends there.
class _HeadCache implements PlayerCache {
  final heads = <String>[];

  @override
  Future<bool> open(String directory, {required int maxBytes}) async => true;

  @override
  Future<Uint8List?> read(String key, {required int position, required int length, Uri? link}) async {
    heads.add(key);
    return null;
  }

  @override
  Future<({int? length, int cached})> state(String key) async => (length: null, cached: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A player cache that opens and holds nothing: enough for a player to read through it.
class _OpenCache implements PlayerCache {
  @override
  Future<bool> open(String directory, {required int maxBytes}) async => true;

  @override
  Map<String, String> headersFor(String key) => {'x-player-cache-key': key};

  @override
  Future<bool> save(String key, String path, {Uri? link}) async => false;

  @override
  Future<({int? length, int cached})> state(String key) async => (length: null, cached: 0);

  @override
  Future<void> forget(Iterable<String> keys) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;
  late AppDatabase db;
  late ChatsRepository chats;
  late SmsRepository sms;
  late GroupMmsRepository groups;
  late AttachmentsRepository cache;
  late List<Uri> downloads;
  late _Settings settings;
  late FakeConnectivityService connectivity;
  late WhenReachable core;

  /// The networks the device is on from now, as the system and the app's
  /// connectivity check then say: with none of them the core is not reached.
  void network(List<ConnectivityResult> results) {
    connectivity
      ..setConnected(!results.every((result) => result == ConnectivityResult.none))
      ..setConnectivityResults(results);
  }

  late List<String> thumbnailsMade;
  late Set<String> undecodable;
  late List<String> framesRead;
  late AttachmentsPreloadWorker worker;
  late AttachmentsOnScreenRepositoryInMemoryImpl onScreen;

  /// Holds the answers for thumbnails until completed: what makes a conversation look whole
  /// runs meanwhile, and whole files wait behind it.
  Completer<void>? thumbnailGate;

  final now = DateTime(2026, 12, 17, 12);

  MessageAttachment picture(String id, {String status = 'ready'}) => MessageAttachment(
    id: id,
    position: 0,
    kindName: 'image',
    statusName: status,
    thumbnailContentType: 'image/jpeg',
    thumbnailWidth: 320,
    thumbnailHeight: 240,
  );

  SmsMessage smsMessage(int id, List<MessageAttachment> attachments, {DateTime? deletedAt, DateTime? at}) => SmsMessage(
    id: id,
    idKey: 's$id',
    externalId: null,
    conversationId: 7,
    fromPhoneNumber: _a,
    toPhoneNumber: _us,
    sendingStatus: SendingStatus.delivered,
    content: '',
    createdAt: at ?? now,
    updatedAt: now,
    deletedAt: deletedAt,
    attachments: attachments,
  );

  GroupMmsMessage groupMessage(int id, List<MessageAttachment> attachments, {DateTime? deletedAt, DateTime? at}) =>
      GroupMmsMessage(
        id: id,
        idKey: 'g$id',
        externalId: null,
        conversationId: 8,
        fromPhoneNumber: _a,
        sendingStatus: SendingStatus.delivered,
        content: '',
        createdAt: at ?? now,
        updatedAt: now,
        deletedAt: deletedAt,
        attachments: attachments,
      );

  void startWorker(AttachmentsRepository repository, {Duration dwell = Duration.zero}) {
    onScreen = AttachmentsOnScreenRepositoryInMemoryImpl();
    // Started under the clock of the test: what the worker listens to and
    // every timer it sets then read that clock.
    worker = withClock(
      Clock.fixed(now),
      () => AttachmentsPreloadWorker(
        chats,
        sms,
        groups,
        repository,
        onScreen,
        settings,
        connectivity,
        core,
        settle: Duration.zero,
        dwell: dwell,
      )..init(),
    );
  }

  Future<bool> eventually(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(deadline)) {
      if (condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return condition();
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('attachments_preload_worker_test_');
    db = AppDatabase(NativeDatabase.memory());
    chats = ChatsRepository(appDatabase: db);
    sms = SmsRepository(appDatabase: db);
    groups = GroupMmsRepository(appDatabase: db);
    downloads = [];
    thumbnailsMade = [];
    undecodable = {};
    framesRead = [];
    thumbnailGate = null;
    settings = _Settings();
    connectivity = FakeConnectivityService(initialConnected: true, initialResult: ConnectivityResult.wifi);
    core = WhenReachable(
      check: connectivity.checkConnection,
      hints: [connectivity.connectivityResultsStream],
      recheckEvery: const Duration(milliseconds: 50),
    );
    cache = AttachmentsRepository.withLinks(
      '${root.path}/cache',
      (ids) async => {
        for (final id in ids)
          id: AttachmentLink(
            url: 'https://core.example/a/$id?token=t',
            thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ),
      },
      httpClient: MockClient((request) async {
        downloads.add(request.url);
        if (request.url.path.endsWith('/thumbnail')) await thumbnailGate?.future;
        return http.Response.bytes([9], 200);
      }),
      pictureThumbnail: (source, target) async {
        final id = source.uri.pathSegments.last;
        thumbnailsMade.add(id);
        if (undecodable.contains(id)) return null;
        return target.writeAsBytes([7]);
      },
      videoThumbnail: (link, target) {
        framesRead.add(link.path);
        return target.writeAsBytes([8]);
      },
    );
    await sms.upsertConversation(
      SmsConversation(id: 7, firstPhoneNumber: _us, secondPhoneNumber: _a, createdAt: now, updatedAt: now),
    );
    await groups.upsertConversation(
      GroupMmsConversation(id: 8, phoneNumbers: const [_us, _a, _b], readOnly: false, createdAt: now, updatedAt: now),
    );
    startWorker(cache);
  });

  tearDown(() async {
    worker.dispose();
    core.dispose();
    cache.dispose();
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('an SMS and a group message that arrive have the thumbnails of their ready files fetched at once', () async {
    await sms.upsertMessage(smsMessage(1, [picture('s1')]));
    await groups.upsertMessage(groupMessage(1, [picture('g1'), picture('g2', status: 'importing')]));

    expect(await eventually(() => cache.thumbnail('s1') != null && cache.thumbnail('g1') != null), isTrue);
    // What the core is still fetching has no thumbnail to ask for yet.
    expect(downloads.map((u) => u.path), unorderedEquals(['/a/s1/thumbnail', '/a/g1/thumbnail']));
  });

  MessageAttachment file(String id, {String kind = 'document', int? size, String status = 'ready'}) =>
      MessageAttachment(id: id, position: 0, kindName: kind, statusName: status, size: size);

  group('fetching ahead by the limit of the network', () {
    test('on Wi-Fi a file within its limit is fetched; a larger one and one of no known size are not', () async {
      await sms.upsertMessage(
        smsMessage(1, [
          file('in', size: 25 * _mb),
          file('over', size: 25 * _mb + 1),
          file('unknown'),
          file('busy', size: 1000, status: 'importing'),
        ]),
      );

      expect(await eventually(() => cache.file('in') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(downloads.map((u) => u.path), ['/a/in']);
    });

    test('on the mobile network the stricter limit holds, and on a network of no known kind too', () async {
      connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
      await sms.upsertMessage(smsMessage(1, [file('small', size: 5 * _mb), file('mid', size: 6 * _mb)]));
      connectivity.setConnectivityResults(const [ConnectivityResult.vpn]);
      await sms.upsertMessage(smsMessage(2, [file('vpn', size: 6 * _mb)]));

      expect(await eventually(() => cache.file('small') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(downloads.map((u) => u.path), ['/a/small']);
    });

    test('a message sent more than a day ago is not new: nothing is fetched ahead for it', () async {
      final older = now.subtract(const Duration(days: 2));
      await sms.upsertMessage(
        smsMessage(1, [
          file('old', size: 1000),
          picture('oldPicture'),
          file('oldVideo', kind: 'video', size: 1000),
        ], at: older),
      );
      await sms.upsertMessage(smsMessage(2, [file('new', size: 1000), picture('newPicture')]));

      expect(await eventually(() => cache.file('new') != null && cache.thumbnail('newPicture') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      // Their tiles ask for them when they come on screen.
      expect(downloads.map((u) => u.path), unorderedEquals(['/a/new', '/a/newPicture/thumbnail']));
      expect(framesRead, isEmpty);
    });

    test('a contact of an old message is fetched all the same', () async {
      await sms.upsertMessage(
        smsMessage(1, [file('card', kind: 'contact', size: 300)], at: now.subtract(const Duration(days: 400))),
      );

      expect(await eventually(() => cache.file('card') != null), isTrue);
    });

    test('on the mobile network a whole file waits while a player reads, and goes when it closes', () async {
      final reading = AttachmentsRepository.withLinks(
        '${root.path}/reading',
        (ids) async => {
          for (final id in ids)
            id: AttachmentLink(
              url: 'https://core.example/a/$id?token=t',
              thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
              expiresAt: DateTime.now().add(const Duration(hours: 1)),
            ),
        },
        httpClient: MockClient((request) async {
          downloads.add(request.url);
          return http.Response.bytes([9], 200);
        }),
        playerCache: _OpenCache(),
      );
      worker.dispose();
      startWorker(reading);
      connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
      expect(await reading.playerCacheHeaders('playing'), isNotNull);

      await sms.upsertMessage(smsMessage(1, [file('doc', size: 1000), picture('p1')]));
      expect(await eventually(() => reading.thumbnail('p1') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(reading.file('doc'), isNull);

      await reading.releaseStreamed('playing');
      expect(await eventually(() => reading.file('doc') != null), isTrue);
      reading.dispose();
    });

    test(
      'a whole file asked for on Wi-Fi is not fetched when its turn comes on the mobile network over its limit',
      () async {
        thumbnailGate = Completer();
        await sms.upsertMessage(smsMessage(1, [picture('p1'), file('big', size: 10 * _mb), file('small', size: _mb)]));
        expect(await eventually(() => downloads.any((u) => u.path == '/a/p1/thumbnail')), isTrue);

        connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
        thumbnailGate!.complete();

        expect(await eventually(() => cache.file('small') != null), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(downloads.map((u) => u.path), isNot(contains('/a/big')));
      },
    );

    test('a limit of 0 fetches nothing ahead, but a contact and a thumbnail are fetched always', () async {
      settings.value = const AttachmentsSettings(wifiLimitMb: 0, mobileLimitMb: 0);
      await sms.upsertMessage(
        smsMessage(1, [file('doc', size: 10), file('card', kind: 'contact', size: 300), picture('p1')]),
      );

      expect(await eventually(() => cache.file('card') != null && cache.thumbnail('p1') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(downloads.map((u) => u.path), unorderedEquals(['/a/card', '/a/p1/thumbnail']));
    });

    test('a file already on the device or on its way is not fetched again', () async {
      await sms.upsertMessage(smsMessage(1, [file('a', size: 10)]));
      await sms.upsertMessage(smsMessage(1, [file('a', size: 10)]));
      expect(await eventually(() => cache.file('a') != null), isTrue);
      await sms.upsertMessage(smsMessage(1, [file('a', size: 10)]));
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(downloads.map((u) => u.path), ['/a/a']);
    });
  });

  group('a thumbnail of its own', () {
    test('a picture that came with none has one made of its file fetched ahead, kept in the thumbnail place', () async {
      await sms.upsertMessage(smsMessage(1, [file('m1', kind: 'image', size: 300000)]));

      expect(await eventually(() => cache.thumbnail('m1') != null), isTrue);
      expect(cache.thumbnail('m1')!.readAsBytesSync(), [7]);
      // Made, not downloaded: the core has no thumbnail of it.
      expect(downloads.map((u) => u.path), ['/a/m1']);
    });

    test('a picture over the limit is not fetched for it, and gets one once its file is opened', () async {
      settings.value = const AttachmentsSettings(wifiLimitMb: 1);
      const big = MessageAttachment(id: 'm2', position: 0, kindName: 'image', statusName: 'ready', size: 2 * _mb);
      await sms.upsertMessage(smsMessage(1, const [big]));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(downloads, isEmpty);
      expect(cache.thumbnail('m2'), isNull);

      // The user opens it; its message on screen makes the thumbnail.
      await cache.fetchFile('m2');
      onScreen.showAttachment(AttachmentOnScreen(attachment: big, conversation: ConversationKind.sms, sentAt: now));

      expect(await eventually(() => cache.thumbnail('m2') != null), isTrue);
    });

    test('a picture that cannot be read is tried once, not at every event of its message', () async {
      undecodable.add('m3');
      final bad = file('m3', kind: 'image', size: 1000);
      await sms.upsertMessage(smsMessage(1, [bad]));
      expect(await eventually(() => thumbnailsMade.contains('m3')), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      await sms.upsertMessage(smsMessage(1, [bad]));
      await sms.upsertMessage(smsMessage(1, [bad]));
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(thumbnailsMade, ['m3']);
      expect(cache.thumbnail('m3'), isNull);
    });

    test('a video that came with none has one made from a frame read by its link, whatever its size', () async {
      await sms.upsertMessage(smsMessage(1, [file('v1', kind: 'video', size: 300 * _mb)]));

      expect(await eventually(() => cache.thumbnail('v1') != null), isTrue);
      expect(cache.thumbnail('v1')!.readAsBytesSync(), [8]);
      expect(framesRead, ['/a/v1']);
      // The file itself, over the limit, is not fetched for it.
      expect(downloads, isEmpty);
    });

    test('a picture the core gave a thumbnail of gets none made', () async {
      await sms.upsertMessage(smsMessage(1, [picture('p1')]));
      expect(await eventually(() => cache.thumbnail('p1') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(thumbnailsMade, isEmpty);
    });
  });

  group('what is on screen', () {
    final old = now.subtract(const Duration(days: 30));

    test('a tile that leaves the screen before it has stayed there has nothing fetched for it', () async {
      worker.dispose();
      startWorker(cache, dwell: const Duration(milliseconds: 150));
      await sms.upsertMessage(smsMessage(1, [picture('p1'), file('d1', size: 1000)], at: old));

      // A scroll passes the picture by; the file stays in view.
      onScreen.showAttachment(
        AttachmentOnScreen(attachment: picture('p1'), conversation: ConversationKind.sms, sentAt: old),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      onScreen.hideAttachment('p1');
      onScreen.showAttachment(
        AttachmentOnScreen(attachment: file('d1', size: 1000), conversation: ConversationKind.sms, sentAt: old),
      );

      expect(await eventually(() => cache.file('d1') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(cache.thumbnail('p1'), isNull);
      expect(downloads.map((u) => u.path), ['/a/d1']);
    });

    test('a video the core has a thumbnail of has its head asked for on Wi-Fi, not on the mobile network', () async {
      MessageAttachment video(String id) => MessageAttachment(
        id: id,
        position: 0,
        kindName: 'video',
        statusName: 'ready',
        thumbnailContentType: 'image/jpeg',
        thumbnailWidth: 320,
        thumbnailHeight: 240,
      );
      final heads = _HeadCache();
      final reading = AttachmentsRepository.withLinks(
        '${root.path}/heads',
        (ids) async => {
          for (final id in ids)
            id: AttachmentLink(
              url: 'https://core.example/a/$id?token=t',
              thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
              expiresAt: DateTime.now().add(const Duration(hours: 1)),
            ),
        },
        httpClient: MockClient((request) async => http.Response.bytes([9], 200)),
        playerCache: heads,
      );
      worker.dispose();
      startWorker(reading);

      await sms.upsertMessage(smsMessage(1, [video('v1')]));
      expect(await eventually(() => heads.heads.contains('v1')), isTrue);

      connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
      await sms.upsertMessage(smsMessage(2, [video('v2')]));
      expect(await eventually(() => reading.thumbnail('v2') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(heads.heads, ['v1']);
      reading.dispose();
    });

    test('a video asked for on Wi-Fi gets no head when its turn comes on the mobile network', () async {
      const video = MessageAttachment(
        id: 'v1',
        position: 0,
        kindName: 'video',
        statusName: 'ready',
        thumbnailContentType: 'image/jpeg',
        thumbnailWidth: 320,
        thumbnailHeight: 240,
      );
      final gate = Completer<void>();
      final heads = _HeadCache();
      final reading = AttachmentsRepository.withLinks(
        '${root.path}/heads',
        (ids) async => {
          for (final id in ids)
            id: AttachmentLink(
              url: 'https://core.example/a/$id?token=t',
              thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
              expiresAt: DateTime.now().add(const Duration(hours: 1)),
            ),
        },
        httpClient: MockClient((request) async {
          downloads.add(request.url);
          await gate.future;
          return http.Response.bytes([9], 200);
        }),
        playerCache: heads,
      );
      worker.dispose();
      startWorker(reading);

      await sms.upsertMessage(smsMessage(1, const [video]));
      expect(await eventually(() => downloads.isNotEmpty), isTrue);
      connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
      gate.complete();

      expect(await eventually(() => reading.thumbnail('v1') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(heads.heads, isEmpty);
      reading.dispose();
    });

    test('an old message whose tile is on screen has its thumbnail and its file within the limit fetched', () async {
      await sms.upsertMessage(smsMessage(1, [picture('p1'), file('d1', size: 1000)], at: old));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(downloads, isEmpty);

      for (final attachment in [picture('p1'), file('d1', size: 1000)]) {
        onScreen.showAttachment(
          AttachmentOnScreen(attachment: attachment, conversation: ConversationKind.sms, sentAt: old),
        );
      }

      expect(await eventually(() => cache.thumbnail('p1') != null && cache.file('d1') != null), isTrue);
    });

    Future<void> history() async {
      for (var i = 1; i <= 6; i++) {
        await sms.upsertMessage(
          smsMessage(i, [picture('p$i'), file('d$i', size: 1000)], at: old.add(Duration(minutes: i))),
        );
      }
    }

    test('a row on screen has the last five messages of its conversation fetched ahead', () async {
      await history();
      onScreen.showConversation((kind: ConversationKind.sms, id: 7));

      expect(await eventually(() => cache.thumbnail('p2') != null && cache.file('d2') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      // The sixth from the end is not among them.
      expect(cache.thumbnail('p1'), isNull);
      expect(cache.file('d1'), isNull);
      expect(downloads, hasLength(10));
    });

    test('a row on screen on the mobile network fetches thumbnails but no whole files', () async {
      connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
      await history();
      onScreen.showConversation((kind: ConversationKind.sms, id: 7));

      expect(await eventually(() => cache.thumbnail('p2') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(downloads.map((u) => u.path).where((path) => path.startsWith('/a/d')), isEmpty);
    });

    test('a row shown on Wi-Fi fetches no whole files once the device is on the mobile network', () async {
      await history();
      thumbnailGate = Completer();
      onScreen.showConversation((kind: ConversationKind.sms, id: 7));
      expect(await eventually(() => downloads.any((u) => u.path.endsWith('/thumbnail'))), isTrue);

      connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);
      thumbnailGate!.complete();

      expect(await eventually(() => cache.thumbnail('p2') != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(downloads.map((u) => u.path).where((path) => path.startsWith('/a/d')), isEmpty);
    });

    test('what is on screen before the worker starts is taken from the state', () async {
      worker.dispose();
      await sms.upsertMessage(smsMessage(1, [picture('p1')], at: old));
      final shown = AttachmentsOnScreenRepositoryInMemoryImpl()
        ..showAttachment(
          AttachmentOnScreen(attachment: picture('p1'), conversation: ConversationKind.sms, sentAt: old),
        );
      worker = withClock(
        Clock.fixed(now),
        () => AttachmentsPreloadWorker(
          chats,
          sms,
          groups,
          cache,
          shown,
          settings,
          connectivity,
          core,
          settle: Duration.zero,
          dwell: Duration.zero,
        )..init(),
      );

      expect(await eventually(() => cache.thumbnail('p1') != null), isTrue);
    });
  });

  group('without a network', () {
    test('nothing is fetched while the device has none, and what waited is fetched when it is back', () async {
      network(const [ConnectivityResult.none]);
      await Future<void>.delayed(Duration.zero);
      await sms.upsertMessage(smsMessage(1, [picture('p1'), file('d1', size: 1000)]));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(downloads, isEmpty);

      network(const [ConnectivityResult.wifi]);

      expect(await eventually(() => cache.thumbnail('p1') != null && cache.file('d1') != null), isTrue);
    });

    test('a fetch that fails as the network goes is tried again when it is back', () async {
      var failing = true;
      final flaky = AttachmentsRepository.withLinks(
        '${root.path}/flaky',
        (ids) async => {
          for (final id in ids)
            id: AttachmentLink(
              url: 'https://core.example/a/$id?token=t',
              thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
              expiresAt: DateTime.now().add(const Duration(hours: 1)),
            ),
        },
        httpClient: MockClient((request) async {
          downloads.add(request.url);
          if (failing) {
            network(const [ConnectivityResult.none]);
            throw const SocketException('Network is unreachable');
          }
          return http.Response.bytes([9], 200);
        }),
      );
      worker.dispose();
      startWorker(flaky);

      await sms.upsertMessage(smsMessage(1, [picture('p1')]));
      expect(await eventually(() => downloads.isNotEmpty), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(flaky.thumbnail('p1'), isNull);

      failing = false;
      network(const [ConnectivityResult.wifi]);

      expect(await eventually(() => flaky.thumbnail('p1') != null), isTrue);
      flaky.dispose();
    });
  });

  test('with a network and no way to the core a fetch is not given up: it goes once the core answers', () async {
    // Wi-Fi with no way out, or a core that restarts: the system reports a
    // network all along.
    connectivity.setConnected(false);
    var attempts = 0;
    var reachableNow = false;
    final unreachable = AttachmentsRepository.withLinks(
      '${root.path}/unreachable',
      (ids) async => {
        for (final id in ids)
          id: AttachmentLink(
            url: 'https://core.example/a/$id?token=t',
            thumbnailUrl: 'https://core.example/a/$id/thumbnail?token=t',
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ),
      },
      httpClient: MockClient((request) async {
        attempts++;
        if (!reachableNow) throw const SocketException('No route to host');
        return http.Response.bytes([9], 200);
      }),
    );
    worker.dispose();
    startWorker(unreachable);

    await sms.upsertMessage(smsMessage(1, [picture('p1')]));
    expect(await eventually(() => attempts == 1 && connectivity.checkCalls >= 1), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // Not begun again while the core does not answer.
    expect(attempts, 1);
    expect(unreachable.thumbnail('p1'), isNull);

    reachableNow = true;
    connectivity.setConnected(true);
    // A change of the network is when the worker looks again.
    connectivity.setConnectivityResults(const [ConnectivityResult.mobile]);

    expect(await eventually(() => unreachable.thumbnail('p1') != null), isTrue);
    unreachable.dispose();
  });

  test('the files of attachments an SMS or a group message no longer has are removed from the device', () async {
    await sms.upsertMessage(smsMessage(1, [picture('s1')]));
    await groups.upsertMessage(groupMessage(1, [picture('g1')]));
    expect(await eventually(() => cache.thumbnail('s1') != null && cache.thumbnail('g1') != null), isTrue);

    // Deleted: the core sends them with no attachments any more.
    await sms.upsertMessages([smsMessage(1, const [], deletedAt: now)], silent: true);
    await groups.upsertMessages([groupMessage(1, const [], deletedAt: now)], silent: true);

    expect(await eventually(() => cache.thumbnail('s1') == null && cache.thumbnail('g1') == null), isTrue);
  });

  group('a message a server of the release before attachments sends again', () {
    // That server sends no `attachments` key at all. Its silence must not
    // read as "the files are gone": the sync cursor moves past the message,
    // so files dropped now would not come back.
    Map<String, dynamic> file(String id) => {
      'id': id,
      'position': 0,
      'kind': 'image',
      'status': 'ready',
      'thumbnail': {'content_type': 'image/jpeg', 'width': 320, 'height': 240},
    };

    Map<String, dynamic> chatWire({List<String>? files}) => {
      'id': 1,
      'idempotency_key': 'c1',
      'sender_id': 'peer',
      'chat_id': 9,
      'content': 'hi',
      'created_at': '2026-12-17T12:00:00Z',
      'updated_at': '2026-12-17T12:00:00Z',
      if (files != null) 'attachments': [for (final id in files) file(id)],
    };

    Map<String, dynamic> smsWire({List<String>? files}) => {
      'id': 1,
      'idempotency_key': 's1',
      'sms_conversation_id': 7,
      'from_phone_number': _a,
      'to_phone_number': _us,
      'sending_status': 'delivered',
      'content': 'hi',
      'inserted_at': '2026-12-17T12:00:00Z',
      'updated_at': '2026-12-17T12:00:00Z',
      if (files != null) 'attachments': [for (final id in files) file(id)],
    };

    Map<String, dynamic> groupWire({List<String>? files}) => {
      'id': 1,
      'idempotency_key': 'g1',
      'group_mms_conversation_id': 8,
      'from_phone_number': _a,
      'sending_status': 'delivered',
      'content': 'hi',
      'inserted_at': '2026-12-17T12:00:00Z',
      'updated_at': '2026-12-17T12:00:00Z',
      if (files != null) 'attachments': [for (final id in files) file(id)],
    };

    test('a chat message keeps its files and the cached ones until an empty list takes them', () async {
      await chats.upsertChat(
        Chat(id: 9, type: ChatType.direct, name: null, createdAt: now, updatedAt: now, members: const []),
      );
      final events = <ChatsEvent>[];
      final sub = chats.eventBus.listen(events.add);
      await chats.upsertMessage(ChatMessagePhxMapper.fromMap(chatWire(files: ['c1'])));
      expect(await eventually(() => cache.thumbnail('c1') != null), isTrue);

      // An update, a page of history, the reply to a send made again.
      await chats.upsertMessage(ChatMessagePhxMapper.fromMap(chatWire()));
      final page = await chats.upsertMessages([ChatMessagePhxMapper.fromMap(chatWire())], silent: true);
      await chats.upsertMessage(ChatMessagePhxMapper.fromMap(chatWire()));

      expect((await chats.getMessageById(1))!.attachments.map((a) => a.id), ['c1']);
      expect(page.single.attachments.map((a) => a.id), ['c1']);

      await chats.upsertMessage(ChatMessagePhxMapper.fromMap(chatWire(files: [])));

      expect(await eventually(() => cache.thumbnail('c1') == null), isTrue);
      expect(await chats.getMessageById(1).then((m) => m!.attachments), isEmpty);
      // Events arrive in order: a removal told by the silent stores would come first.
      expect(events.whereType<ChatAttachmentsRemove>().map((e) => e.attachmentIds), [
        ['c1'],
      ]);
      expect(events.whereType<ChatMessageUpdate>().map((e) => e.message.attachments.map((a) => a.id).toList()), [
        ['c1'],
        ['c1'],
        ['c1'],
        <String>[],
      ]);
      await sub.cancel();
    });

    test('an SMS keeps its files and the cached ones until an empty list takes them', () async {
      final events = <SmsEvent>[];
      final sub = sms.eventBus.listen(events.add);
      await sms.upsertMessage(SmsMessagePhxMapper.fromMap(smsWire(files: ['s1'])));
      expect(await eventually(() => cache.thumbnail('s1') != null), isTrue);

      // An update, a page of history, the reply to a send made again.
      await sms.upsertMessage(SmsMessagePhxMapper.fromMap(smsWire()));
      final page = await sms.upsertMessages([SmsMessagePhxMapper.fromMap(smsWire())], silent: true);
      await sms.upsertMessage(SmsMessagePhxMapper.fromMap(smsWire()));

      expect((await sms.getMessageById(1))!.attachments.map((a) => a.id), ['s1']);
      expect(page.single.attachments.map((a) => a.id), ['s1']);

      await sms.upsertMessage(SmsMessagePhxMapper.fromMap(smsWire(files: [])));

      expect(await eventually(() => cache.thumbnail('s1') == null), isTrue);
      expect(await sms.getMessageById(1).then((m) => m!.attachments), isEmpty);
      expect(events.whereType<SmsAttachmentsRemove>().map((e) => e.attachmentIds), [
        ['s1'],
      ]);
      expect(events.whereType<SmsMessageUpdate>().map((e) => e.message.attachments.map((a) => a.id).toList()), [
        ['s1'],
        ['s1'],
        ['s1'],
        <String>[],
      ]);
      await sub.cancel();
    });

    test('a group message keeps its files and the cached ones until an empty list takes them', () async {
      final events = <GroupMmsEvent>[];
      final sub = groups.eventBus.listen(events.add);
      await groups.upsertMessage(GroupMmsPhxMapper.messageFromMap(groupWire(files: ['g1'])));
      expect(await eventually(() => cache.thumbnail('g1') != null), isTrue);

      // An update, a page of history, the reply to a send made again.
      await groups.upsertMessage(GroupMmsPhxMapper.messageFromMap(groupWire()));
      final page = await groups.upsertMessages([GroupMmsPhxMapper.messageFromMap(groupWire())], silent: true);
      await groups.upsertMessage(GroupMmsPhxMapper.messageFromMap(groupWire()));

      expect((await groups.getMessageHistory(8)).firstWhere((m) => m.id == 1).attachments.map((a) => a.id), ['g1']);
      expect(page.single.attachments.map((a) => a.id), ['g1']);

      await groups.upsertMessage(GroupMmsPhxMapper.messageFromMap(groupWire(files: [])));

      expect(await eventually(() => cache.thumbnail('g1') == null), isTrue);
      expect((await groups.getMessageHistory(8)).firstWhere((m) => m.id == 1).attachments, isEmpty);
      expect(events.whereType<GroupMmsAttachmentsRemove>().map((e) => e.attachmentIds), [
        ['g1'],
      ]);
      expect(events.whereType<GroupMmsMessageUpdate>().map((e) => e.message.attachments.map((a) => a.id).toList()), [
        ['g1'],
        ['g1'],
        ['g1'],
        <String>[],
      ]);
      await sub.cancel();
    });
  });

  test('once disposed it fetches nothing more', () async {
    worker.dispose();

    await sms.upsertMessage(smsMessage(1, [picture('s1')]));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(downloads, isEmpty);
  });
}
