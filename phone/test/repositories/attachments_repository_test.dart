import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logging/logging.dart';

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
  AttachmentLinks links({Set<String> unknown = const {}}) => AttachmentLinks((ids) async {
    asked.add(ids);
    linkSeq++;
    return {
      for (final id in ids)
        if (!unknown.contains(id))
          id: AttachmentLinkInfo(
            url: 'https://core.example/api/v1/attachments/$id?token=t$linkSeq',
            thumbnailUrl: 'https://core.example/api/v1/attachments/$id/thumbnail?token=t$linkSeq',
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ),
    };
  });

  AttachmentsRepository cacheOver(
    Future<http.Response> Function(http.Request request) handler, {
    AttachmentLinks? of,
  }) => AttachmentsRepository.withLinks('${root.path}/cache', of ?? links(), httpClient: MockClient(handler));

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

  test(
    'a link for a player is the kept one, a new one when asked afresh, and none for what the core gives none',
    () async {
      final cache = cacheOver((request) async => http.Response('', 500), of: links(unknown: {'gone'}));

      expect((await cache.linkOf('a'))!.queryParameters['token'], 't1');
      expect((await cache.linkOf('a'))!.queryParameters['token'], 't1');
      // The source refused it: the core is asked again.
      expect((await cache.linkOf('a', fresh: true))!.queryParameters['token'], 't2');
      expect(await cache.linkOf('gone'), isNull);
      cache.dispose();
    },
  );

  test('a file the core does not give is a failure with the status, and nothing is left on the device', () async {
    final gone = cacheOver((request) async => http.Response('{"code":"attachment_not_found"}', 404));
    final forbidden = cacheOver((request) async => http.Response('{"code":"forbidden"}', 403));
    final unknown = cacheOver((request) async => http.Response.bytes([1], 200), of: links(unknown: {'a'}));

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
      links(),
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
}
