import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

void main() {
  late Directory root;
  late List<List<String>> asked;
  late int linkSeq;

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachments_cache_test_');
    asked = [];
    linkSeq = 0;
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// Links whose token changes with every request to the core.
  Future<Map<String, AttachmentLink>> links(List<String> ids, {Set<String> unknown = const {}}) async {
    asked.add(ids);
    linkSeq++;
    return {
      for (final id in ids)
        if (!unknown.contains(id))
          id: AttachmentLink(
            url: 'https://core.example/api/v1/attachments/$id?token=t$linkSeq',
            thumbnailUrl: 'https://core.example/api/v1/attachments/$id/thumbnail?token=t$linkSeq',
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ),
    };
  }

  AttachmentsRepository cacheOver(
    Future<http.Response> Function(http.Request request) handler, {
    Future<Map<String, AttachmentLink>> Function(List<String> ids)? of,
  }) => AttachmentsRepository.withLinks('${root.path}/cache', of ?? links, httpClient: MockClient(handler));

  test('a file not on the device is downloaded by a link asked for then, and is there afterwards', () async {
    final requests = <Uri>[];
    final cache = cacheOver((request) async {
      requests.add(request.url);
      return http.Response.bytes([1, 2, 3], 200);
    });
    expect(cache.file('a'), isNull);

    final file = await cache.fetchFile('a');

    expect(file.readAsBytesSync(), [1, 2, 3]);
    expect(cache.file('a')?.path, file.path);
    expect(requests.single.path, '/api/v1/attachments/a');
    // The second ask is answered from the device.
    await cache.fetchFile('a');
    expect(requests, hasLength(1));
    // Nothing half-written is left beside it.
    expect(Directory('${root.path}/cache').listSync().map((e) => e.uri.pathSegments.last), ['a']);
    cache.dispose();
  });

  test('the thumbnail is kept apart from the file', () async {
    final cache = cacheOver((request) async {
      return http.Response.bytes(request.url.path.endsWith('/thumbnail') ? [9] : [1, 2, 3], 200);
    });

    final thumbnail = await cache.fetchThumbnail('a');

    expect(thumbnail.readAsBytesSync(), [9]);
    expect(cache.thumbnail('a'), isNotNull);
    expect(cache.file('a'), isNull);
    cache.dispose();
  });

  test('everyone who asks for a file meanwhile shares one download', () async {
    var requests = 0;
    final answer = Completer<void>();
    final cache = cacheOver((request) async {
      requests++;
      await answer.future;
      return http.Response.bytes([1], 200);
    });

    final both = Future.wait([cache.fetchFile('a'), cache.fetchFile('a')]);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    answer.complete();
    final files = await both;

    expect(requests, 1);
    expect(files.first.path, files.last.path);
    cache.dispose();
  });

  test('the thumbnails of a page are asked of the core as one request for links', () async {
    final cache = cacheOver((request) async => http.Response.bytes([1], 200));

    await Future.wait([
      for (final id in ['a', 'b', 'c']) cache.fetchThumbnail(id),
    ]);

    expect(asked, [
      ['a', 'b', 'c'],
    ]);
    cache.dispose();
  });

  test('a link the core refuses is asked for again once, and the download goes on with the new one', () async {
    final tokens = <String?>[];
    final cache = cacheOver((request) async {
      tokens.add(request.url.queryParameters['token']);
      return tokens.length == 1 ? http.Response('{"code":"token_expired"}', 401) : http.Response.bytes([1], 200);
    });

    final file = await cache.fetchFile('a');

    expect(file.readAsBytesSync(), [1]);
    expect(tokens, ['t1', 't2']);
    cache.dispose();
  });

  test('a link the file store calls a bad request, as one does an expired link, is asked for again once', () async {
    final tokens = <String?>[];
    final cache = cacheOver((request) async {
      tokens.add(request.url.queryParameters['token']);
      return tokens.length == 1 ? http.Response('<Error><Code>Bad</Code></Error>', 400) : http.Response.bytes([1], 200);
    });

    final file = await cache.fetchFile('a');

    expect(file.readAsBytesSync(), [1]);
    expect(tokens, ['t1', 't2']);
    cache.dispose();
  });

  test('a link the core forbids is asked for again once, and the download goes on with the new one', () async {
    final tokens = <String?>[];
    final cache = cacheOver((request) async {
      tokens.add(request.url.queryParameters['token']);
      return tokens.length == 1 ? http.Response('{"code":"forbidden"}', 403) : http.Response.bytes([1], 200);
    });

    final file = await cache.fetchFile('a');

    expect(file.readAsBytesSync(), [1]);
    expect(tokens, ['t1', 't2']);
    cache.dispose();
  });

  test('a body shorter than its length is no file, and nothing of it is left', () async {
    final cache = AttachmentsRepository.withLinks(
      '${root.path}/cache',
      links,
      httpClient: MockClient.streaming((request, _) async {
        // Two bytes of four, and the stream ends cleanly.
        return http.StreamedResponse(Stream.value(const [1, 2]), 200, contentLength: 4);
      }),
    );

    await expectLater(cache.fetchFile('a'), throwsA(isA<AttachmentDownloadException>()));
    expect(cache.file('a'), isNull);
    expect(Directory('${root.path}/cache').listSync(), isEmpty);
    cache.dispose();
  });

  group('a download that stalls', () {
    const idle = Duration(milliseconds: 100);

    test('fails once its body brings no bytes for a while, and nothing of it is left', () async {
      final body = StreamController<List<int>>();
      addTearDown(body.close);
      final cache = AttachmentsRepository.withLinks(
        '${root.path}/cache',
        links,
        httpClient: MockClient.streaming((request, _) async {
          body.add(const [1]);
          return http.StreamedResponse(body.stream, 200, contentLength: 4);
        }),
        downloadIdleTimeout: idle,
      );
      final watch = Stopwatch()..start();

      await expectLater(cache.fetchFile('a').timeout(const Duration(seconds: 3)), throwsA(isA<TimeoutException>()));

      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(Directory('${root.path}/cache').listSync(), isEmpty);
      cache.dispose();
    });

    test('fails when the answer does not come for a while', () async {
      final cache = AttachmentsRepository.withLinks(
        '${root.path}/cache',
        links,
        httpClient: MockClient.streaming((request, _) => Completer<http.StreamedResponse>().future),
        downloadIdleTimeout: idle,
      );
      final watch = Stopwatch()..start();

      await expectLater(cache.fetchFile('a').timeout(const Duration(seconds: 3)), throwsA(isA<TimeoutException>()));

      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      cache.dispose();
    });

    test('goes on while bytes keep coming, however long it takes in all', () async {
      final cache = AttachmentsRepository.withLinks(
        '${root.path}/cache',
        links,
        httpClient: MockClient.streaming((request, _) async {
          Stream<List<int>> body() async* {
            for (var i = 0; i < 4; i++) {
              await Future<void>.delayed(idle ~/ 2);
              yield const [1];
            }
          }

          return http.StreamedResponse(body(), 200, contentLength: 4);
        }),
        downloadIdleTimeout: idle,
      );

      expect((await cache.fetchFile('a')).lengthSync(), 4);
      cache.dispose();
    });
  });

  test('a shared download that fails fails for all who wait, and the next ask downloads again', () async {
    var requests = 0;
    final answer = Completer<void>();
    final cache = cacheOver((request) async {
      requests++;
      if (requests == 1) {
        await answer.future;
        return http.Response('{"code":"internal_server_error"}', 500);
      }
      return http.Response.bytes([1], 200);
    });

    final first = cache.fetchFile('a');
    final second = cache.fetchFile('a');
    // Both wait on the one request before it is answered.
    await Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return requests == 0;
    });
    answer.complete();
    await expectLater(first, throwsA(isA<AttachmentDownloadException>()));
    await expectLater(second, throwsA(isA<AttachmentDownloadException>()));
    expect(requests, 1);

    expect((await cache.fetchFile('a')).readAsBytesSync(), [1]);
    expect(requests, 2);
    cache.dispose();
  });

  test(
    'a link for a player is the kept one, a new one when asked afresh, and none for what the core gives none',
    () async {
      final cache = cacheOver((request) async => http.Response('', 500), of: (ids) => links(ids, unknown: {'gone'}));

      expect((await cache.linkOf('a'))!.queryParameters['token'], 't1');
      expect((await cache.linkOf('a'))!.queryParameters['token'], 't1');
      // The source refused it: the core is asked again.
      expect((await cache.linkOf('a', fresh: true))!.queryParameters['token'], 't2');
      expect(await cache.linkOf('gone'), isNull);
      cache.dispose();
    },
  );

  test('a link about to expire is not handed out again: the core is asked for a new one', () async {
    var asks = 0;
    Future<Map<String, AttachmentLink>> shortLived(List<String> ids) async {
      asks++;
      final soon = DateTime.now().add(AttachmentsRepository.linkExpiryMargin ~/ 2);
      return {
        for (final id in ids)
          id: AttachmentLink(url: 'https://core.example/$id?n=$asks', thumbnailUrl: null, expiresAt: soon),
      };
    }

    final cache = cacheOver((request) async => http.Response('', 500), of: shortLived);

    expect((await cache.linkOf('a'))!.queryParameters['n'], '1');
    expect((await cache.linkOf('a'))!.queryParameters['n'], '2');
    cache.dispose();
  });

  test('a file the core does not give is a failure with the status, and nothing is left on the device', () async {
    final gone = cacheOver((request) async => http.Response('{"code":"attachment_not_found"}', 404));
    final forbidden = cacheOver((request) async => http.Response('{"code":"forbidden"}', 403));
    final unknown = cacheOver(
      (request) async => http.Response.bytes([1], 200),
      of: (ids) => links(ids, unknown: {'a'}),
    );

    await expectLater(
      gone.fetchFile('a'),
      throwsA(isA<AttachmentDownloadException>().having((e) => e.statusCode, 'statusCode', 404)),
    );
    await expectLater(
      forbidden.fetchFile('a'),
      throwsA(isA<AttachmentDownloadException>().having((e) => e.statusCode, 'statusCode', 403)),
    );
    // The core gave no link at all: the user may not read it, or it is gone.
    await expectLater(
      unknown.fetchFile('a'),
      throwsA(isA<AttachmentDownloadException>().having((e) => e.statusCode, 'statusCode', isNull)),
    );
    expect(
      Directory('${root.path}/cache').existsSync() ? Directory('${root.path}/cache').listSync() : const [],
      isEmpty,
    );
    for (final cache in [gone, forbidden, unknown]) {
      cache.dispose();
    }
  });

  test('a download the connection breaks fails without the link, and logs nothing of it', () async {
    final records = <String>[];
    final level = Logger.root.level;
    Logger.root.level = Level.ALL;
    final listening = Logger.root.onRecord.listen((record) => records.add('${record.message} ${record.error}'));
    addTearDown(() async {
      await listening.cancel();
      Logger.root.level = level;
    });
    // What the platform's client throws carries the address it was asked for.
    final refused = cacheOver((request) async => throw http.ClientException('Connection refused', request.url));
    final broken = AttachmentsRepository.withLinks(
      '${root.path}/cache',
      links,
      httpClient: MockClient.streaming((request, _) async {
        Stream<List<int>> body() async* {
          yield [1, 2];
          throw http.ClientException('Connection closed', request.url);
        }

        return http.StreamedResponse(body(), 200, contentLength: 4);
      }),
    );

    for (final cache in [refused, broken]) {
      await expectLater(
        cache.fetchFile('a'),
        throwsA(predicate<Object>((e) => !e.toString().contains('token='), 'an error without the link')),
      );
      cache.dispose();
    }
    expect(records.where((record) => record.contains('token=')), isEmpty);
    // Nothing half-written stays in the cache.
    expect(
      Directory('${root.path}/cache').existsSync() ? Directory('${root.path}/cache').listSync() : const [],
      isEmpty,
    );
  });

  test('a download that fails logs neither the id of the attachment nor a path, only the type and status', () async {
    final records = <String>[];
    final level = Logger.root.level;
    Logger.root.level = Level.ALL;
    final listening = Logger.root.onRecord.listen((record) => records.add('${record.message} ${record.error}'));
    addTearDown(() async {
      await listening.cancel();
      Logger.root.level = level;
    });
    const id = 'private-attachment-id';
    final cache = AttachmentsRepository.withLinks(
      '${root.path}/cache',
      links,
      httpClient: MockClient.streaming((request, _) async {
        return http.StreamedResponse(Stream.value(const [1, 2]), 200, contentLength: 4);
      }),
    );

    await expectLater(cache.fetchFile(id), throwsA(isA<AttachmentDownloadException>()));

    expect(records, isNotEmpty);
    expect(records.where((record) => record.contains(id) || record.contains(root.path)), isEmpty);
    expect(records.last, contains('AttachmentDownloadException (200)'));
    cache.dispose();
  });

  group('a download that runs while its files are removed', () {
    late Completer<void> answer;
    late int requests;

    AttachmentsRepository held() {
      answer = Completer<void>();
      requests = 0;
      return cacheOver((request) async {
        requests++;
        if (requests == 1) await answer.future;
        return http.Response.bytes([1, 2], 200);
      });
    }

    Future<void> started() => Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return requests == 0;
    });

    test('by its message deleted is not put in place, and the next ask downloads it again', () async {
      final cache = held();
      final file = cache.fetchFile('a');
      await started();

      await cache.remove(['a']);
      answer.complete();

      await expectLater(file, throwsA(isA<AttachmentGoneException>()));
      expect(cache.file('a'), isNull);
      expect(Directory('${root.path}/cache').listSync(), isEmpty);
      expect((await cache.fetchFile('a')).readAsBytesSync(), [1, 2]);
      cache.dispose();
    });

    test('by the cache cleared is not put in place', () async {
      final cache = held();
      final file = cache.fetchFile('a');
      await started();

      await cache.wipe();
      answer.complete();

      await expectLater(file, throwsA(isA<AttachmentGoneException>()));
      expect(cache.file('a'), isNull);
      // Asked after the clearing, a file is kept.
      expect((await cache.fetchFile('b')).readAsBytesSync(), [1, 2]);
      cache.dispose();
    });
  });

  test('the files a sender has just sent become the cached ones, and are removed with their message', () async {
    final cache = cacheOver((request) async => fail('nothing is to be downloaded'));
    final sent = File('${root.path}/prepared.jpg')..writeAsBytesSync([1, 2]);
    final thumbnail = File('${root.path}/thumbnail.jpg')..writeAsBytesSync([3]);

    await cache.adopt('a', file: sent, thumbnail: thumbnail);

    expect((await cache.fetchFile('a')).readAsBytesSync(), [1, 2]);
    expect(cache.thumbnail('a')?.readAsBytesSync(), [3]);
    expect(sent.existsSync(), isFalse);

    await cache.remove(['a']);

    expect(cache.file('a'), isNull);
    expect(cache.thumbnail('a'), isNull);
    cache.dispose();
  });
  group('a thumbnail of its own', () {
    AttachmentsRepository making({PictureThumbnailMaker? picture, VideoThumbnailMaker? video}) =>
        AttachmentsRepository.withLinks(
          '${root.path}/cache',
          links,
          httpClient: MockClient((request) async => http.Response.bytes([1, 2, 3], 200)),
          pictureThumbnail: picture,
          videoThumbnail: video,
        );

    test('a picture whose file is here gets one in the thumbnail place; one whose file is not, none', () async {
      final sources = <String>[];
      final cache = making(
        picture: (source, target) {
          sources.add(source.path);
          return target.writeAsBytes([7]);
        },
      );
      await cache.fetchFile('a');

      final made = await cache.ownThumbnail('a', AttachmentKind.image);
      expect(made?.readAsBytesSync(), [7]);
      expect(cache.thumbnail('a')?.path, made?.path);
      expect(await cache.ownThumbnail('b', AttachmentKind.image), isNull);
      // Made once: asked again, the one made answers.
      await cache.ownThumbnail('a', AttachmentKind.image);
      expect(sources, ['${root.path}/cache/a']);
      // Nothing of the work is left beside it.
      expect(
        Directory('${root.path}/cache').listSync().map((e) => e.uri.pathSegments.last),
        unorderedEquals(['a', 'a.thumb']),
      );
      cache.dispose();
    });

    test('a picture the platform cannot read is not tried again until its files go', () async {
      var tries = 0;
      final cache = making(
        picture: (source, target) async {
          tries++;
          return null;
        },
      );
      await cache.fetchFile('a');

      expect(await cache.ownThumbnail('a', AttachmentKind.image), isNull);
      expect(await cache.ownThumbnail('a', AttachmentKind.image), isNull);
      expect(tries, 1);

      // Its message is deleted and it comes again: it is tried once more.
      await cache.remove(['a']);
      await cache.fetchFile('a');
      await cache.ownThumbnail('a', AttachmentKind.image);
      expect(tries, 2);
      cache.dispose();
    });

    test('a failure that may pass leaves no mark, and the next ask tries again', () async {
      var tries = 0;
      final cache = making(
        picture: (source, target) async {
          tries++;
          throw const FileSystemException('disk full');
        },
      );
      await cache.fetchFile('a');

      expect(await cache.ownThumbnail('a', AttachmentKind.image), isNull);
      expect(await cache.ownThumbnail('a', AttachmentKind.image), isNull);
      expect(tries, 2);
      cache.dispose();
    });

    test('a video gets one from its link, without its file; other kinds get none', () async {
      final links = <Uri>[];
      final cache = making(
        video: (link, target) {
          links.add(link);
          return target.writeAsBytes([8]);
        },
      );

      expect((await cache.ownThumbnail('v', AttachmentKind.video))?.readAsBytesSync(), [8]);
      expect(links.single.path, '/api/v1/attachments/v');
      expect(cache.file('v'), isNull);
      expect(await cache.ownThumbnail('d', AttachmentKind.document), isNull);
      cache.dispose();
    });

    test('the arrival of a downloaded file is told by its id, a thumbnail not', () async {
      final cache = making();
      final arrived = <String>[];
      final sub = cache.fetched.listen(arrived.add);

      await cache.fetchFile('a');
      await cache.fetchThumbnail('b');
      await cache.fetchFile('a');
      await Future<void>.delayed(Duration.zero);

      expect(arrived, ['a']);
      await sub.cancel();
      cache.dispose();
    });
  });

  group('a file for a player of the platform', () {
    late Directory folder;

    AttachmentsRepository cache({required bool named}) => AttachmentsRepository.withLinks(
      folder.path,
      links,
      httpClient: MockClient((request) async => http.Response('', 404)),
      namesFilesForPlayers: named,
    );

    MessageAttachment attachment(String kind, {String? name, String? type}) =>
        MessageAttachment(id: 'a', position: 0, kindName: kind, statusName: 'ready', fileName: name, contentType: type);

    setUp(() {
      folder = Directory('${root.path}/cache')..createSync(recursive: true);
      File('${folder.path}/a').writeAsBytesSync([1, 2, 3]);
    });

    test('where the platform tells a format by the name, is a link that ends as the name does', () async {
      final files = cache(named: true);

      final file = await files.playable(attachment('video', name: 'Clip.MOV', type: 'video/mp4'));

      expect(file!.path, '${folder.path}/.named/a.mov');
      expect(file.readAsBytesSync(), [1, 2, 3]);
      // A link beside the cache, relative so that it holds when the folders move.
      expect(Link(file.path).targetSync(), '../a');
      // Asked again, it is the same link.
      expect((await files.playable(attachment('video', name: 'Clip.MOV')))!.path, file.path);
      files.dispose();
    });

    test('with no extension in the name goes by the type, and a video by what a phone makes', () async {
      final files = cache(named: true);

      expect((await files.playable(attachment('audio', name: 'song', type: 'audio/mpeg')))!.path, endsWith('/a.mp3'));
      expect((await files.playable(attachment('voice', type: 'audio/mp4')))!.path, endsWith('/a.m4a'));
      expect((await files.playable(attachment('video', type: 'application/octet-stream')))!.path, endsWith('/a.mp4'));
      // Nothing tells what a sound is: the file itself, as before.
      expect((await files.playable(attachment('audio')))!.path, '${folder.path}/a');
      files.dispose();
    });

    test('elsewhere is the file itself, and nothing when the file is not on the device', () async {
      final plain = cache(named: false);
      expect((await plain.playable(attachment('video', name: 'clip.mp4')))!.path, '${folder.path}/a');
      expect(Directory('${folder.path}/.named').existsSync(), isFalse);
      plain.dispose();

      File('${folder.path}/a').deleteSync();
      final files = cache(named: true);
      expect(await files.playable(attachment('video', name: 'clip.mp4')), isNull);
      files.dispose();
    });

    test('the link is not counted, not trimmed as a file, and goes with a wipe', () async {
      final files = cache(named: true);
      await files.playable(attachment('video', name: 'clip.mp4'));

      expect((await files.usage()).total, 3);
      expect(await files.trim(unusedFor: const Duration(days: 30), maxBytes: 3), 0);
      expect(File('${folder.path}/a').existsSync(), isTrue);

      await files.wipe();
      expect(Directory('${folder.path}/.named').existsSync(), isFalse);
      files.dispose();
    });
  });

  group('trim', () {
    late Directory folder;
    final now = DateTime(2026, 12, 19, 12);

    File put(String name, {required int bytes, required Duration ago}) {
      final file = File('${folder.path}/$name')..writeAsBytesSync(List.filled(bytes, 1));
      file.setLastModifiedSync(now.subtract(ago));
      return file;
    }

    List<String> left() => folder.listSync().map((e) => e.uri.pathSegments.last).toList()..sort();

    setUp(() => folder = Directory('${root.path}/cache')..createSync(recursive: true));

    test('removes what was not used within the period, and keeps the rest', () async {
      final cache = cacheOver((request) async => http.Response('', 404));
      put('old', bytes: 1, ago: const Duration(days: 31));
      put('old.thumb', bytes: 1, ago: const Duration(days: 40));
      put('new', bytes: 1, ago: const Duration(days: 29));

      expect(await withClock(Clock.fixed(now), () => cache.trim(unusedFor: const Duration(days: 30))), 2);
      expect(left(), ['new']);
      cache.dispose();
    });

    test('over the size limit, removes what was used longest ago until the rest fits', () async {
      final cache = cacheOver((request) async => http.Response('', 404));
      put('a', bytes: 400, ago: const Duration(days: 3));
      put('b', bytes: 400, ago: const Duration(days: 1));
      put('c', bytes: 400, ago: const Duration(days: 2));
      put('d', bytes: 100, ago: const Duration(hours: 1));

      expect(
        await withClock(Clock.fixed(now), () => cache.trim(unusedFor: const Duration(days: 30), maxBytes: 800)),
        2,
      );
      expect(left(), ['b', 'd']);
      cache.dispose();
    });

    test('a copy made of a file for another app is counted, trimmed, removed with its file and wiped', () async {
      final cache = cacheOver((request) async => http.Response('', 404));
      File copy(String id, {required Duration ago}) {
        final file = File('${cache.copiesPath}/$id/Report.pdf')
          ..createSync(recursive: true)
          ..writeAsBytesSync(List.filled(300, 1));
        file.setLastModifiedSync(now.subtract(ago));
        return file;
      }

      put('a', bytes: 300, ago: const Duration(days: 1));
      final old = copy('old', ago: const Duration(hours: 25));
      final ofA = copy('a', ago: const Duration(hours: 23));
      final other = copy('b', ago: const Duration(hours: 1));
      // What the share plugin keeps of a shared file on Android, beside the cache.
      final shared = File('${root.path}/share_plus/Report.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);

      expect(await cache.sizeBytes(), 1200);
      expect((await cache.usage()).total, 1200);

      // A day, whatever the period of the cache; the folder goes with its copy.
      expect(await withClock(Clock.fixed(now), () => cache.trim(unusedFor: const Duration(days: 30))), 1);
      expect(old.parent.existsSync(), isFalse);
      expect(ofA.existsSync(), isTrue);

      await cache.remove(['a']);
      expect(ofA.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);

      await cache.wipe();
      expect(other.existsSync(), isFalse);
      expect(await cache.sizeBytes(), 0);
      expect(shared.parent.existsSync(), isFalse);
      cache.dispose();
    });

    test('a file half written that nothing writes to any more goes, whatever the period and the size', () async {
      final cache = cacheOver((request) async => http.Response('', 404));
      // Left by runs of the app that ended in the middle of a download.
      put('a.part123', bytes: 1000, ago: const Duration(hours: 2));
      put('a.thumb.part9.jpg', bytes: 1000, ago: const Duration(days: 90));
      // A download that goes on, and a whole file used a moment ago.
      put('b.part77', bytes: 1000, ago: const Duration(minutes: 5));
      put('c', bytes: 1000, ago: const Duration(minutes: 5));

      expect(await withClock(Clock.fixed(now), () => cache.trim(unusedFor: const Duration(days: 30))), 2);
      expect(left(), ['b.part77', 'c']);
      cache.dispose();
    });

    test('passes by a file still being written, and does nothing without a folder', () async {
      final cache = cacheOver((request) async => http.Response('', 404));
      put('a.part123', bytes: 1000, ago: const Duration(minutes: 59));
      put('a.thumb.part9.jpg', bytes: 1000, ago: const Duration(minutes: 1));

      expect(await withClock(Clock.fixed(now), () => cache.trim(unusedFor: const Duration(days: 30), maxBytes: 0)), 0);
      expect(left(), ['a.part123', 'a.thumb.part9.jpg']);
      folder.deleteSync(recursive: true);
      expect(await withClock(Clock.fixed(now), () => cache.trim(unusedFor: const Duration(days: 30))), 0);
      cache.dispose();
    });
  });
}
