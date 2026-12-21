import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// The player's cache as the repository sees it: what it holds whole, by key,
/// written out on [save] as the platform's would.
class _FakePlayerCache implements PlayerCache {
  _FakePlayerCache({this.opens = true});

  final bool opens;
  final whole = <String, List<int>>{};

  /// What is kept of content not held whole: its length and how many of its
  /// bytes are kept, made whole by a [save] from a link as long as [fills]
  /// says.
  final partial = <String, ({int length, int cached})>{};
  bool fills = true;
  final savedFrom = <Uri>[];
  final calls = <String>[];
  String? openedIn;
  int? openedWith;

  /// Holds [save] until completed, to see a write-out shared.
  Completer<void>? gate;

  /// Holds a [save] from a link until completed, to see what is told meanwhile.
  Completer<void>? linkGate;

  @override
  Map<String, String> headersFor(String key) => {'x-player-cache-key': key};

  @override
  Future<bool> open(String directory, {required int maxBytes}) async {
    calls.add('open');
    openedIn = directory;
    openedWith = maxBytes;
    if (opens) Directory(directory).createSync(recursive: true);
    return opens;
  }

  @override
  Future<({int? length, int cached})> state(String key) async {
    calls.add('state $key');
    final kept = whole[key];
    if (kept != null) return (length: kept.length, cached: kept.length);
    final part = partial[key];
    return part == null ? (length: null, cached: 0) : (length: part.length, cached: part.cached);
  }

  @override
  Future<bool> fill(String key, Uri link, {int position = 0, int? length}) async {
    calls.add('fill $key');
    return false;
  }

  @override
  Future<bool> save(String key, String path, {Uri? link}) async {
    if (link != null) {
      calls.add('save $key from link');
      savedFrom.add(link);
      await linkGate?.future;
      if (!fills) return false;
      final part = partial.remove(key);
      if (part != null) whole[key] = List.filled(part.length, 1);
    } else {
      calls.add('save $key');
    }
    await gate?.future;
    final bytes = whole[key];
    if (bytes == null) return false;
    File(path).writeAsBytesSync(bytes);
    return true;
  }

  @override
  Future<Uint8List?> read(String key, {required int position, required int length, Uri? link}) async {
    calls.add('read $key');
    return null;
  }

  @override
  Future<({int width, int height, int? durationMs})?> picture(
    String key,
    String path, {
    Uri? link,
    int maxSide = 0,
    int timeMs = 0,
  }) async {
    calls.add('picture $key');
    return null;
  }

  @override
  Future<List<String>> complete() async {
    calls.add('complete');
    return whole.keys.toList();
  }

  @override
  Future<void> forget(Iterable<String> keys) async => calls.add('forget ${keys.join(',')}');

  @override
  Future<void> clear() async => calls.add('clear');

  @override
  bool isPiece(String path) => path.endsWith('.exo');
}

void main() {
  test('the platform cache tells the pieces of both forks from their bookkeeping', () {
    const cache = PlayerCache();
    expect(cache.isPiece('/c/.stream/3/1.0.100.v3.exo'), isTrue);
    expect(cache.isPiece('/c/.stream/0123abcd.0.data'), isTrue);
    expect(cache.isPiece('/c/.stream/0123abcd.524290.data'), isTrue);
    expect(cache.isPiece('/c/.stream/0123abcd.index'), isFalse);
    expect(cache.isPiece('/c/.stream/1a2b.uid'), isFalse);
    expect(cache.isPiece('/c/.stream/data'), isFalse);
  });

  late Directory root;
  late String cachePath;
  late List<Uri> requests;
  late int linkAsks;

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachments_stream_cache_test_');
    cachePath = '${root.path}/cache';
    requests = [];
    linkAsks = 0;
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<Map<String, AttachmentLink>> links(List<String> ids) async {
    linkAsks++;
    return {
      for (final id in ids)
        id: AttachmentLink(
          url: 'https://core.example/api/v1/attachments/$id?token=t',
          thumbnailUrl: null,
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
        ),
    };
  }

  AttachmentsRepository cacheWith(PlayerCache stream) => AttachmentsRepository.withLinks(
    cachePath,
    links,
    httpClient: MockClient((request) async {
      requests.add(request.url);
      return http.Response.bytes([7, 7], 200);
    }),
    playerCache: stream,
  );

  List<String> filesIn(String path) =>
      Directory(path).listSync().whereType<File>().map((e) => e.uri.pathSegments.last).toList()..sort();

  group('the headers a player reads a link with', () {
    test('key the cache by the id of the attachment, and open it once in a folder inside the cache', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);

      expect(await cache.playerCacheHeaders('a'), {'x-player-cache-key': 'a'});
      expect(await cache.playerCacheHeaders('b'), {'x-player-cache-key': 'b'});

      expect(stream.calls, ['open']);
      expect(Directory(stream.openedIn!).parent.path, cachePath);
      expect(stream.openedWith, AttachmentsRepository.playerCacheMaxBytes);
      cache.dispose();
    });

    test('are none where the platform player has no cache, and it is not asked again', () async {
      final stream = _FakePlayerCache(opens: false);
      final cache = cacheWith(stream);

      expect(await cache.playerCacheHeaders('a'), isNull);
      expect(await cache.playerCacheHeaders('a'), isNull);
      expect(stream.calls, ['open']);
      cache.dispose();
    });
  });

  group('keeping what was played', () {
    test('makes the ordinary file of the attachment when the cache holds all of it, and tells of it', () async {
      final stream = _FakePlayerCache()..whole['a'] = [1, 2, 3];
      final cache = cacheWith(stream);
      final fetched = <String>[];
      final sub = cache.fetched.listen(fetched.add);
      await cache.playerCacheHeaders('a');

      final file = await cache.keepStreamed('a');

      expect(file?.readAsBytesSync(), [1, 2, 3]);
      expect(cache.file('a')?.path, file?.path);
      // Nothing half-written is left beside it, and nothing was downloaded.
      expect(filesIn(cachePath), ['a']);
      expect(requests, isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(fetched, ['a']);
      await sub.cancel();
      cache.dispose();
    });

    test('makes no file while the cache does not hold all of it', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      expect(await cache.keepStreamed('a'), isNull);
      expect(filesIn(cachePath), isEmpty);
      cache.dispose();
    });

    test('answers with the file already there without asking the cache', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');
      File('$cachePath/a').writeAsBytesSync([5]);

      expect((await cache.keepStreamed('a'))?.readAsBytesSync(), [5]);
      expect(stream.calls, ['open']);
      cache.dispose();
    });

    test('is one write-out for everyone who asks meanwhile', () async {
      final stream = _FakePlayerCache()
        ..whole['a'] = [1]
        ..gate = Completer();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      final first = cache.keepStreamed('a');
      final second = cache.keepStreamed('a');
      stream.gate!.complete();

      expect((await first)?.path, (await second)?.path);
      expect(stream.calls.where((call) => call.startsWith('save')), hasLength(1));
      cache.dispose();
    });

    test('asks nothing of the cache when it was never opened and has no folder: streaming as before', () async {
      final stream = _FakePlayerCache()..whole['a'] = [1];
      final cache = cacheWith(stream);

      expect(await cache.keepStreamed('a'), isNull);
      await cache.releaseStreamed('a');
      await cache.remove(['a']);
      await cache.fetchFile('a');
      await cache.wipe();

      expect(stream.calls, isEmpty);
      expect(requests, hasLength(1));
      cache.dispose();
    });

    test('opens the cache left by another run to make the file of what it holds', () async {
      Directory('$cachePath/.stream').createSync(recursive: true);
      final stream = _FakePlayerCache()..whole['a'] = [1, 2];
      final cache = cacheWith(stream);

      expect((await cache.keepStreamed('a'))?.readAsBytesSync(), [1, 2]);
      expect(stream.calls, ['open', 'save a']);
      cache.dispose();
    });

    test('a file asked for by the user is made of what was played whole, with no download', () async {
      final stream = _FakePlayerCache()..whole['a'] = [1, 2, 3];
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      final file = await cache.fetchFile('a');

      expect(file.readAsBytesSync(), [1, 2, 3]);
      expect(requests, isEmpty);
      cache.dispose();
    });

    test('a file asked for by the user is downloaded when nothing of it was played', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      final file = await cache.fetchFile('a');

      expect(file.readAsBytesSync(), [7, 7]);
      expect(requests, hasLength(1));
      cache.dispose();
    });
  });

  group('a file asked for by the user, played in part', () {
    // More missing than the gaps of a player that read to the end: the
    // player's own close leaves it as it is.
    const length = AttachmentsRepository.streamGapMaxBytes * 3;
    test('is written from the cache with only what is missing read by its link, and the copy goes', () async {
      final stream = _FakePlayerCache()..partial['a'] = (length: length, cached: 1000);
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');
      await cache.releaseStreamed('a');
      stream.calls.clear();

      final file = await cache.fetchFile('a');

      expect(file.lengthSync(), length);
      expect(stream.calls, ['save a', 'state a', 'save a from link', 'forget a']);
      expect(stream.savedFrom.single.path, '/api/v1/attachments/a');
      // No download of the whole file, and nothing half-written left beside it.
      expect(requests, isEmpty);
      expect(filesIn(cachePath), ['a']);
      cache.dispose();
    });

    test('tells the share kept while what is missing comes', () async {
      final stream = _FakePlayerCache()
        ..partial['a'] = (length: length, cached: length ~/ 2)
        ..linkGate = Completer();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');
      await cache.releaseStreamed('a');

      final file = cache.fetchFile('a');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(cache.progressOf('a').value, 0.5);

      stream.linkGate!.complete();
      await file;
      expect(cache.progressOf('a').value, isNull);
      cache.dispose();
    });

    test('keeps the copy while a player still reads it', () async {
      final stream = _FakePlayerCache()..partial['a'] = (length: length, cached: 1000);
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      await cache.fetchFile('a');

      expect(stream.calls.where((call) => call.startsWith('forget')), isEmpty);
      await cache.releaseStreamed('a');
      expect(stream.calls.last, 'forget a');
      cache.dispose();
    });

    test('is downloaded as a whole when the cache cannot complete it, and the part played goes', () async {
      final stream = _FakePlayerCache()
        ..partial['a'] = (length: length, cached: 1000)
        ..fills = false;
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');
      await cache.releaseStreamed('a');
      stream.calls.clear();

      final file = await cache.fetchFile('a');

      expect(file.readAsBytesSync(), [7, 7]);
      // Once by a fresh link, then the download.
      expect(stream.calls, ['save a', 'state a', 'save a from link', 'save a from link', 'forget a']);
      expect(requests, hasLength(1));
      cache.dispose();
    });

    test('is downloaded as a whole when larger than the cache keeps', () async {
      final stream = _FakePlayerCache()
        ..partial['a'] = (length: AttachmentsRepository.playerCacheMaxBytes + 1, cached: 1000);
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');
      await cache.releaseStreamed('a');

      await cache.fetchFile('a');

      expect(stream.savedFrom, isEmpty);
      expect(requests, hasLength(1));
      cache.dispose();
    });
  });

  group('content kept whole by a run that ended before its file was made', () {
    test('becomes its file when the cache is trimmed, with no link and no request', () async {
      Directory('$cachePath/.stream').createSync(recursive: true);
      final stream = _FakePlayerCache()..whole['a'] = [1, 2, 3];
      final cache = cacheWith(stream);
      final fetched = <String>[];
      final sub = cache.fetched.listen(fetched.add);

      await cache.trim(unusedFor: const Duration(days: 30));

      expect(cache.file('a')?.readAsBytesSync(), [1, 2, 3]);
      expect(stream.calls, ['open', 'complete', 'save a', 'forget a']);
      expect(linkAsks, 0);
      expect(requests, isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(fetched, ['a']);
      await sub.cancel();
      cache.dispose();
    });

    test('is left to the player that reads it now, and a key that names no file here is passed by', () async {
      final stream = _FakePlayerCache()
        ..whole['a'] = [1]
        ..whole['../b'] = [1]
        ..whole['.c'] = [1];
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      await cache.trim(unusedFor: const Duration(days: 30));

      expect(stream.calls, ['open', 'complete']);
      expect(filesIn(cachePath), isEmpty);
      cache.dispose();
    });

    test('is left to a player that opens it while its file is written', () async {
      Directory('$cachePath/.stream').createSync(recursive: true);
      final stream = _FakePlayerCache()
        ..whole['a'] = [1]
        ..gate = Completer();
      final cache = cacheWith(stream);

      final trimming = cache.trim(unusedFor: const Duration(days: 30));
      await Future<void>.delayed(Duration.zero);
      await cache.playerCacheHeaders('a');
      stream.gate!.complete();
      await trimming;

      expect(cache.file('a'), isNotNull);
      expect(stream.calls.where((call) => call.startsWith('forget')), isEmpty);
      cache.dispose();
    });

    test('is not looked for while the cache was never opened and has no folder', () async {
      final stream = _FakePlayerCache()..whole['a'] = [1];
      final cache = cacheWith(stream);

      await cache.trim(unusedFor: const Duration(days: 30));

      expect(stream.calls, isEmpty);
      cache.dispose();
    });
  });

  group('the gaps a player left', () {
    test('are fetched when they are few, and the file is made', () async {
      final stream = _FakePlayerCache()..partial['a'] = (length: 3000, cached: 2996);
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      final file = await cache.keepStreamed('a', fillGaps: true);

      expect(file?.lengthSync(), 3000);
      expect(stream.calls, ['open', 'save a', 'state a', 'save a from link']);
      // By the link of the attachment, the player's own, and no download of the file.
      expect(stream.savedFrom.single.path, '/api/v1/attachments/a');
      expect(requests, isEmpty);
      cache.dispose();
    });

    test('are not fetched when more is missing than a few bytes: a part the user skipped', () async {
      final size = AttachmentsRepository.streamGapMaxBytes * 3;
      final stream = _FakePlayerCache()..partial['a'] = (length: size, cached: size ~/ 3);
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      expect(await cache.keepStreamed('a', fillGaps: true), isNull);
      expect(stream.calls, ['open', 'save a', 'state a']);
      cache.dispose();
    });

    test('are not fetched unless asked: a player that has not read to the end', () async {
      final stream = _FakePlayerCache()..partial['a'] = (length: 2, cached: 1);
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      expect(await cache.keepStreamed('a'), isNull);
      expect(stream.calls, ['open', 'save a']);
      cache.dispose();
    });

    test('are fetched by a fresh link once when the first one fails', () async {
      final stream = _FakePlayerCache()
        ..partial['a'] = (length: 2, cached: 1)
        ..fills = false;
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      expect(await cache.keepStreamed('a', fillGaps: true), isNull);
      expect(stream.savedFrom, hasLength(2));
      expect(stream.calls.where((call) => call.endsWith('from link')), hasLength(2));
      cache.dispose();
    });
  });

  group('when a player is done', () {
    test('the cache drops its copy once the file is there', () async {
      final stream = _FakePlayerCache()..whole['a'] = [1];
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      await cache.releaseStreamed('a');

      expect(cache.file('a'), isNotNull);
      expect(stream.calls, ['open', 'save a', 'forget a']);
      cache.dispose();
    });

    test('the cache keeps what it has of a file played in part, for the next time', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      await cache.releaseStreamed('a');

      // Not read to the end: what is missing is not even measured.
      expect(stream.calls, ['open', 'save a']);
      cache.dispose();
    });

    test('the gaps are filled only when the player read to the end', () async {
      final stream = _FakePlayerCache()..partial['a'] = (length: 3000, cached: 2996);
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');
      await cache.playerCacheHeaders('a');

      await cache.releaseStreamed('a');
      expect(stream.savedFrom, isEmpty);
      await cache.releaseStreamed('a', readToEnd: true);

      expect(stream.savedFrom, hasLength(1));
      expect(cache.file('a')?.lengthSync(), 3000);
      cache.dispose();
    });

    test('a release with no reader counted does nothing and counts no reader off', () async {
      final stream = _FakePlayerCache()..whole['a'] = [1];
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('b');
      stream.calls.clear();

      await cache.releaseStreamed('a');

      expect(stream.calls, isEmpty);
      expect(cache.reading.value, isTrue);
      cache.dispose();
    });

    test('the copy stays when a player opens it again while its file is written', () async {
      final stream = _FakePlayerCache()
        ..whole['a'] = [1]
        ..gate = Completer();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');

      final releasing = cache.releaseStreamed('a');
      await Future<void>.delayed(Duration.zero);
      await cache.playerCacheHeaders('a');
      stream.gate!.complete();
      await releasing;

      expect(cache.file('a'), isNotNull);
      expect(stream.calls.where((call) => call.startsWith('forget')), isEmpty);
      cache.dispose();
    });
  });

  group('the limits of the cache', () {
    late Directory pieces;
    final now = DateTime(2026, 12, 19, 12);

    File put(String path, {required int bytes, required Duration ago}) {
      final file = File(path)
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(bytes, 1));
      file.setLastModifiedSync(now.subtract(ago));
      return file;
    }

    setUp(() => pieces = Directory('$cachePath/.stream')..createSync(recursive: true));

    test('count what the player keeps of files played in part, and remove it with the files', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);
      put('$cachePath/a', bytes: 100, ago: const Duration(days: 1));
      final oldPiece = put('${pieces.path}/3/1.0.100.v3.exo', bytes: 400, ago: const Duration(days: 40));
      final newPiece = put('${pieces.path}/4/2.0.100.v3.exo', bytes: 400, ago: const Duration(days: 2));
      final bookkeeping = put('${pieces.path}/abc.uid', bytes: 10, ago: const Duration(days: 90));

      expect(await cache.sizeBytes(), 910);
      // By the period, then by the size: the piece used longest ago goes first.
      expect(
        await withClock(Clock.fixed(now), () => cache.trim(unusedFor: const Duration(days: 30), maxBytes: 150)),
        2,
      );

      expect(oldPiece.existsSync(), isFalse);
      expect(newPiece.existsSync(), isFalse);
      expect(File('$cachePath/a').existsSync(), isTrue);
      expect(bookkeeping.existsSync(), isTrue);
      cache.dispose();
    });

    test('clearing empties the player cache through itself as well as its folder', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);
      await cache.playerCacheHeaders('a');
      put('${pieces.path}/3/1.0.100.v3.exo', bytes: 400, ago: Duration.zero);

      put('$cachePath/b', bytes: 10, ago: Duration.zero);
      put('$cachePath/b.thumb', bytes: 10, ago: Duration.zero);

      await cache.wipe();

      expect(stream.calls, ['open', 'clear']);
      // Its folder is the cache's, which stays open in it: what is in there
      // went through the cache itself.
      expect(Directory(cachePath).listSync().map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last), [
        '.stream',
      ]);
      cache.dispose();
    });

    test('clearing opens the cache a run before left, to empty it through itself', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);

      await cache.wipe();

      expect(stream.calls, ['open', 'clear']);
      expect(Directory(pieces.path).existsSync(), isTrue);
      cache.dispose();
    });

    test('clearing removes the whole folder where the platform has no such cache', () async {
      final stream = _FakePlayerCache(opens: false);
      final cache = cacheWith(stream);

      await cache.wipe();

      expect(stream.calls, ['open']);
      expect(Directory(cachePath).existsSync(), isFalse);
      cache.dispose();
    });

    test('at sign-out, with no repository open, the folder is emptied through the player cache', () async {
      final stream = _FakePlayerCache();
      put('${pieces.path}/3/1.0.100.v3.exo', bytes: 400, ago: Duration.zero);
      put('$cachePath/b', bytes: 10, ago: Duration.zero);

      await AttachmentsRepository.wipeFolder(cachePath, playerCache: stream);

      expect(stream.calls, ['open', 'clear']);
      expect(stream.openedIn, pieces.path);
      expect(File('$cachePath/b').existsSync(), isFalse);
      expect(pieces.existsSync(), isTrue);
    });

    test('at sign-out, a folder with no player cache in it is removed whole, the cache not opened', () async {
      final stream = _FakePlayerCache();
      pieces.deleteSync(recursive: true);
      put('$cachePath/b', bytes: 10, ago: Duration.zero);

      await AttachmentsRepository.wipeFolder(cachePath, playerCache: stream);

      expect(stream.calls, isEmpty);
      expect(Directory(cachePath).existsSync(), isFalse);
    });

    test('a deleted message takes its pieces in the player cache with it', () async {
      final stream = _FakePlayerCache();
      final cache = cacheWith(stream);

      await cache.remove(['a', 'b']);

      expect(stream.calls, ['open', 'forget a,b']);
      cache.dispose();
    });
  });
}
