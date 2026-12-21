import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/messaging/attachments/media_head.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

Uint8List _box(String type, List<int> payload) {
  final size = 8 + payload.length;
  return Uint8List.fromList([
    (size >> 24) & 0xff,
    (size >> 16) & 0xff,
    (size >> 8) & 0xff,
    size & 0xff,
    ...type.codeUnits,
    ...payload,
  ]);
}

List<int> _u32(int value) => [(value >> 24) & 0xff, (value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff];

/// A video file of 4 MB of media over 20 s, its index at the end, as phones write it.
Uint8List _video() {
  final ftyp = _box('ftyp', 'isom\x00\x00\x02\x00'.codeUnits);
  final mdat = _box('mdat', List.filled(4 * 1000 * 1000, 7));
  final mvhd = _box('mvhd', [0, 0, 0, 0, ..._u32(0), ..._u32(0), ..._u32(1000), ..._u32(20000)]);
  return Uint8List.fromList([...ftyp, ...mdat, ..._box('moov', mvhd)]);
}

/// The player's cache over content held in memory: it counts every range it has to fetch, as a
/// request of the network would be, and takes a picture of content whose head it holds.
class _Store implements AttachmentStreamCache {
  _Store(this.content);

  final Map<String, Uint8List> content;
  final held = <String, List<bool>>{};
  final known = <String>{};
  final fetched = <(String, int, int)>[];
  final links = <Uri>[];
  final pictures = <String>[];

  /// The ids whose content has no picture.
  final noPicture = <String>{};

  /// Holds [picture] and [fill] until completed, to see what is removed meanwhile.
  Completer<void>? pictureGate;
  Completer<void>? fillGate;
  final forgotten = <String>[];

  /// Fails the next reads by the network with an error of the platform, as a refused link does.
  int refuse = 0;

  /// The tokens of links by which [fill] answers that its range did not come, as the platform
  /// answers a link refused when the first bytes are held already and nothing threw.
  final unfilledBy = <String>{};

  void _take(String key, int from, int to, Uri link) {
    if (refuse > 0) {
      refuse--;
      throw PlatformException(code: 'player_cache', message: 'HttpDataSourceException');
    }
    links.add(link);
    final bytes = held.putIfAbsent(key, () => List.filled(content[key]!.length, false));
    known.add(key);
    var at = from;
    while (at < to) {
      if (bytes[at]) {
        at++;
        continue;
      }
      final start = at;
      while (at < to && !bytes[at]) {
        bytes[at] = true;
        at++;
      }
      fetched.add((key, start, at));
    }
  }

  @override
  Map<String, String> headersFor(String key) => {'x-player-cache-key': key};

  @override
  Future<bool> open(String directory, {required int maxBytes}) async {
    Directory(directory).createSync(recursive: true);
    return true;
  }

  @override
  Future<({int? length, int cached})> state(String key) async {
    final bytes = held[key];
    if (!known.contains(key) || bytes == null) return (length: null, cached: 0);
    return (length: bytes.length, cached: bytes.where((b) => b).length);
  }

  @override
  Future<Uint8List?> read(String key, {required int position, required int length, Uri? link}) async {
    final data = content[key]!;
    final end = min(data.length, position + length);
    if (link == null) return null;
    _take(key, position, end, link);
    return Uint8List.sublistView(data, position, end);
  }

  @override
  Future<bool> fill(String key, Uri link, {int position = 0, int? length}) async {
    await fillGate?.future;
    if (unfilledBy.contains(link.queryParameters['token'])) return false;
    final data = content[key]!;
    _take(key, position, length == null ? data.length : min(data.length, position + length), link);
    return true;
  }

  @override
  Future<({int width, int height, int? durationMs})?> picture(
    String key,
    String path, {
    Uri? link,
    int maxSide = 0,
    int timeMs = 0,
  }) async {
    pictures.add('$key $maxSide');
    await pictureGate?.future;
    if (noPicture.contains(key)) return null;
    // The extractor reads the index and the first frame: both must be held already for no
    // request to be made here; whatever is not is fetched and counted.
    final data = content[key]!;
    _take(key, 0, 64, link!);
    _take(key, data.length - 30, data.length, link);
    File(path).writeAsBytesSync([1, 2, 3]);
    return (width: 640, height: 360, durationMs: 20000);
  }

  @override
  Future<bool> save(String key, String path, {Uri? link}) async => false;

  @override
  Future<List<String>> complete() async => const [];

  @override
  Future<void> forget(Iterable<String> keys) async => forgotten.addAll(keys);

  @override
  Future<void> clear() async {}

  @override
  bool isPiece(String path) => false;
}

void main() {
  late Directory root;
  late int linkSeq;
  late List<String> fromLink;
  late List<String> fromFile;
  late List<String> fromFrame;

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachments_head_thumbnail_test_');
    linkSeq = 0;
    fromLink = [];
    fromFile = [];
    fromFrame = [];
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  AttachmentLinks links() => AttachmentLinks((ids) async {
    linkSeq++;
    return {
      for (final id in ids)
        id: AttachmentLinkInfo(
          url: 'https://core.example/api/v1/attachments/$id?token=t$linkSeq',
          thumbnailUrl: null,
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
        ),
    };
  });

  AttachmentsRepository cacheWith(AttachmentStreamCache stream) => AttachmentsRepository.withLinks(
    '${root.path}/cache',
    links(),
    streamCache: stream,
    pictureThumbnail: (source, target) async {
      fromFrame.add(source.path);
      expect(source.readAsBytesSync(), [1, 2, 3]);
      return target..writeAsBytesSync([9]);
    },
    videoThumbnail: (link, target) async {
      fromLink.add(link.path);
      return target..writeAsBytesSync([8]);
    },
    videoFileThumbnail: (source, target) async {
      fromFile.add(source.path);
      return target..writeAsBytesSync([6]);
    },
  );

  group('the head of a file that needs no frame', () {
    test('is kept by the same ranges, with no picture taken and no thumbnail made, and not asked twice', () async {
      final store = _Store({'v': _video()});
      final cache = cacheWith(store);

      await cache.keepHead('v');

      expect(store.fetched, hasLength(3));
      expect(store.pictures, isEmpty);
      expect(cache.thumbnail('v'), isNull);
      await cache.keepHead('v');
      expect(store.fetched, hasLength(3));
      cache.dispose();
    });

    test('asks a fresh link once when a range is not filled by the first', () async {
      final store = _Store({'v': _video()})..unfilledBy.add('t1');
      final cache = cacheWith(store);

      await cache.keepHead('v');

      expect(store.links.last.queryParameters['token'], 't2');
      cache.dispose();
    });

    test('fetched while the cache is cleared, is dropped from the player cache when it ends', () async {
      final store = _Store({'v': _video()})..fillGate = Completer();
      final cache = cacheWith(store);

      final keeping = cache.keepHead('v');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await cache.wipe();
      store.fillGate!.complete();
      await keeping;

      expect(store.forgotten, ['v']);
      cache.dispose();
    });

    test('is not fetched for a file that is on the device', () async {
      final store = _Store({'v': _video()});
      final cache = cacheWith(store);
      File('${root.path}/cache/v')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);

      await cache.keepHead('v');

      expect(store.fetched, isEmpty);
      cache.dispose();
    });
  });

  group('the thumbnail of a video that came with none', () {
    test('is cut from its head, fetched into the player cache by three ranges, none twice', () async {
      final video = _video();
      final store = _Store({'v': video});
      final cache = cacheWith(store);

      final made = await cache.ownThumbnail('v', AttachmentKind.video);

      expect(made?.readAsBytesSync(), [9]);
      expect(made?.path, '${root.path}/cache/v.thumb');
      // The first read, the index at the end, the rest of the first seconds (3 s of 200 KB/s).
      const media = 16 + 8;
      expect(store.fetched, [
        ('v', 0, MediaHead.probeBytes),
        // The index at the end, from the block of 64 KB it lies in.
        ('v', (media + 4 * 1000 * 1000) - (media + 4 * 1000 * 1000) % MediaHead.tailAlign, video.length),
        ('v', MediaHead.probeBytes, media + 600000),
      ]);
      expect(store.pictures, ['v 640']);
      expect(fromLink, isEmpty);
      // The frame it was made of is not left behind.
      expect(
        Directory('${root.path}/cache').listSync().map((e) => e.path.split('/').last),
        unorderedEquals(['v.thumb', '.stream']),
      );
      // Asked again it is read from the device.
      expect((await cache.ownThumbnail('v', AttachmentKind.video))?.path, made?.path);
      expect(store.fetched, hasLength(3));
      cache.dispose();
    });

    test('of content with no picture leaves the mark, and is not tried again', () async {
      final store = _Store({'v': _video()})..noPicture.add('v');
      final cache = cacheWith(store);

      expect(await cache.ownThumbnail('v', AttachmentKind.video), isNull);
      expect(File('${root.path}/cache/v.nothumb').existsSync(), isTrue);
      expect(await cache.ownThumbnail('v', AttachmentKind.video), isNull);
      expect(store.pictures, hasLength(1));
      cache.dispose();
    });

    test('asks a fresh link once when the first is refused', () async {
      final store = _Store({'v': _video()})..refuse = 1;
      final cache = cacheWith(store);

      expect((await cache.ownThumbnail('v', AttachmentKind.video))?.readAsBytesSync(), [9]);
      expect(store.links.map((link) => link.queryParameters['token']).toSet(), {'t2'});
      cache.dispose();
    });

    test('asks a fresh link once when a range of its head is not filled by the first', () async {
      final store = _Store({'v': _video()})..unfilledBy.add('t1');
      final cache = cacheWith(store);

      expect((await cache.ownThumbnail('v', AttachmentKind.video))?.readAsBytesSync(), [9]);
      expect(store.links.last.queryParameters['token'], 't2');
      cache.dispose();
    });

    test('is not made, and no mark is left, when the network fails twice: it may pass', () async {
      final store = _Store({'v': _video()})..refuse = 2;
      final cache = cacheWith(store);

      expect(await cache.ownThumbnail('v', AttachmentKind.video), isNull);
      expect(File('${root.path}/cache/v.nothumb').existsSync(), isFalse);
      // The next ask tries again.
      expect((await cache.ownThumbnail('v', AttachmentKind.video))?.readAsBytesSync(), [9]);
      cache.dispose();
    });

    test('whose message is deleted while it is made is not put in place, and its head goes', () async {
      final store = _Store({'v': _video()})..pictureGate = Completer();
      final cache = cacheWith(store);

      final making = cache.ownThumbnail('v', AttachmentKind.video);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(store.pictures, hasLength(1));
      await cache.remove(['v']);
      store.forgotten.clear();
      store.pictureGate!.complete();

      expect(await making, isNull);
      expect(File('${root.path}/cache/v.thumb').existsSync(), isFalse);
      expect(File('${root.path}/cache/v.nothumb').existsSync(), isFalse);
      expect(store.forgotten, ['v']);
      cache.dispose();
    });

    test('is made of its file when that is on the device, fetching nothing', () async {
      final store = _Store({'v': _video()});
      final cache = cacheWith(store);
      File('${root.path}/cache/v')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);

      expect((await cache.ownThumbnail('v', AttachmentKind.video))?.readAsBytesSync(), [6]);
      expect(fromFile, ['${root.path}/cache/v']);
      expect(store.fetched, isEmpty);
      cache.dispose();
    });

    test('is made of a frame read by its link where the platform has no player cache', () async {
      final cache = cacheWith(_NoCache());

      expect((await cache.ownThumbnail('v', AttachmentKind.video))?.readAsBytesSync(), [8]);
      expect(fromLink, ['/api/v1/attachments/v']);
      cache.dispose();
    });
  });
}

class _NoCache implements AttachmentStreamCache {
  @override
  Future<bool> open(String directory, {required int maxBytes}) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
