import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// A player cache that only says which files are pieces of kept content.
class _Pieces implements PlayerCache {
  @override
  bool isPiece(String path) => path.endsWith('.exo');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('attachments_cache_usage_test_'));

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  void put(String name, int size) {
    File('${root.path}/cache/$name')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(size, 0));
  }

  AttachmentsRepository cacheWith(Map<String, String> kinds) => AttachmentsRepository.withLinks(
    '${root.path}/cache',
    (ids) async => {},
    playerCache: _Pieces(),
    storedKinds: () async => kinds,
  );

  test('every file is counted once, under what its attachment is', () async {
    put('v1', 1000);
    put('v2', 500);
    put('p1', 300);
    put('voice1', 40);
    put('song1', 60);
    put('doc1', 7);
    put('card1', 2);
    put('any1', 1);
    // Beside the files themselves.
    put('v1.thumb', 20);
    put('p1.nothumb', 0);
    // Its message is gone from the device.
    put('gone', 9);
    // What a player kept of a file read in part, and the bookkeeping beside it.
    put('.stream/0/3.0.1700000000000.v3.exo', 4000);
    put('.stream/0/3.8192.1700000000001.v3.exo', 96);
    put('.stream/index.uid', 5);

    final cache = cacheWith({
      'v1': 'video',
      'v2': 'video',
      'p1': 'image',
      'voice1': 'voice',
      'song1': 'audio',
      'doc1': 'document',
      'card1': 'contact',
      'any1': 'file',
    });
    final usage = await cache.usage();

    expect(usage.of(AttachmentsCachePart.videos), 1500);
    expect(usage.of(AttachmentsCachePart.photos), 300);
    expect(usage.of(AttachmentsCachePart.audio), 100);
    expect(usage.of(AttachmentsCachePart.files), 10);
    expect(usage.of(AttachmentsCachePart.partlyDownloaded), 4096);
    expect(usage.of(AttachmentsCachePart.other), 20 + 9 + 5);
    // The parts are the whole of what the size counts.
    expect(usage.total, await cache.sizeBytes());
    expect(usage.parts, AttachmentsCachePart.values);
    cache.dispose();
  });

  test('a kind this build does not know is a file, and a part that takes nothing is not listed', () async {
    put('new1', 11);

    final cache = cacheWith({'new1': 'hologram'});
    final usage = await cache.usage();

    expect(usage.of(AttachmentsCachePart.files), 11);
    expect(usage.parts, [AttachmentsCachePart.files]);
    cache.dispose();
  });

  test('with no folder there is nothing, and with no database every file is left over', () async {
    final none = cacheWith(const {});
    expect(await none.usage(), AttachmentsCacheUsage.empty);
    none.dispose();

    put('a', 8);
    final unknown = AttachmentsRepository.withLinks('${root.path}/cache', (ids) async => {});
    expect((await unknown.usage()).of(AttachmentsCachePart.other), 8);
    unknown.dispose();
  });
}
