import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio/just_audio.dart';

import 'package:webtrit_phone/services/audio_playback/audio_playback.dart';

void main() {
  final mp3 = Uint8List.fromList([0x49, 0x44, 0x33, 4, 0, 0, 1, 2, 3]);

  // ignore: experimental_member_use
  Future<List<int>> bytesOf(StreamAudioSource source, [int? start]) async =>
      // ignore: experimental_member_use
      (await source.request(start)).stream.expand((chunk) => chunk).toList();

  group('on a device', () {
    late Directory shelf;
    late DeviceAudioClipStore store;

    setUp(() {
      shelf = Directory.systemTemp.createTempSync('clips');
      store = DeviceAudioClipStore(shelves: {AudioClipShelf.callRecordings: shelf.path});
    });

    tearDown(() => shelf.deleteSync(recursive: true));

    AudioClipPlace at(String key) => (shelf: AudioClipShelf.callRecordings, cacheKey: key, uri: null);

    test('a fetched clip is kept in a file and fetched once', () async {
      var fetches = 0;
      Future<Uint8List> fetch() async {
        fetches++;
        return mp3;
      }

      final first = await store.fetched(fetch: fetch, place: at('r1.mp3')) as UriAudioSource;
      final again = await store.fetched(fetch: fetch, place: at('r1.mp3')) as UriAudioSource;

      expect(File.fromUri(first.uri).readAsBytesSync(), mp3);
      expect(again.uri, first.uri);
      expect(fetches, 1);
    });

    test('a clip asked for again while it is fetched waits for that fetch', () async {
      var fetches = 0;
      final arrives = Completer<Uint8List>();
      Future<Uint8List> fetch() {
        fetches++;
        return arrives.future;
      }

      final first = store.fetched(fetch: fetch, place: at('r1.mp3'));
      final again = store.fetched(fetch: fetch, place: at('r1.mp3'));
      arrives.complete(mp3);

      final sources = await Future.wait([first, again]);
      expect(fetches, 1);
      expect((sources.last as UriAudioSource).uri, (sources.first as UriAudioSource).uri);
      expect(File.fromUri((sources.first as UriAudioSource).uri).readAsBytesSync(), mp3);
    });

    test('a fetch that failed leaves nothing behind and is tried again', () async {
      var fetches = 0;
      Future<Uint8List> fetch() async {
        if (fetches++ == 0) throw const SocketException('offline');
        return mp3;
      }

      await expectLater(store.fetched(fetch: fetch, place: at('r4.mp3')), throwsA(isA<SocketException>()));
      expect(shelf.listSync(recursive: true), isEmpty);

      final source = await store.fetched(fetch: fetch, place: at('r4.mp3')) as UriAudioSource;
      expect(File.fromUri(source.uri).readAsBytesSync(), mp3);
    });

    test('a key with separators stays a name on its shelf, and nothing can leave it', () {
      const base = '/var/cache/voicemail';
      final voicemail = DeviceAudioClipStore(shelves: const {AudioClipShelf.voicemail: base});
      final remote = Uri.parse('https://example.com/vm/audio.mp3');
      final cases = <String?, String?>{
        'vm-42': '$base/vm-42',
        '../../etc/passwd': '$base/.._.._etc_passwd',
        '..': null,
        '.': null,
        // Without a key the uri path segments are used, sanitized.
        null: '$base/vm_audio.mp3',
      };
      cases.forEach((key, path) {
        expect(
          voicemail.fileOf((shelf: AudioClipShelf.voicemail, cacheKey: key, uri: remote))?.path,
          path,
          reason: 'key $key',
        );
      });
      expect(voicemail.fileOf((shelf: AudioClipShelf.callRecordings, cacheKey: 'k', uri: remote)), isNull);
    });

    test('a kind with no shelf plays from memory and keeps nothing', () async {
      final source = await DeviceAudioClipStore().fetched(fetch: () async => mp3, place: at('r5.mp3'));

      // ignore: experimental_member_use
      expect(await bytesOf(source as StreamAudioSource), mp3);
      expect(shelf.listSync(recursive: true), isEmpty);
    });
  });
  group('what a device keeps, for the cache settings', () {
    late Directory root;
    late DeviceAudioClipStore store;

    setUp(() {
      root = Directory.systemTemp.createTempSync('kept');
      store = DeviceAudioClipStore(
        shelves: {
          AudioClipShelf.voicemail: '${root.path}/media_cache',
          AudioClipShelf.callRecordings: '${root.path}/call_recordings',
        },
        playerCache: '${root.path}/just_audio_cache',
      );
    });

    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    void write(String relativePath, int size) => File('${root.path}/$relativePath')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(size, 0));

    test('voicemail counts its shelf and what the player streamed by itself, nested files too', () async {
      write('media_cache/vm-1', 100);
      write('media_cache/nested/vm-2', 50);
      write('just_audio_cache/remote/audio.mp3', 25);
      write('call_recordings/r1.mp3', 7);

      expect(await store.keptBytes(AudioClipShelf.voicemail), 175);
      expect(await store.keptBytes(AudioClipShelf.callRecordings), 7);
    });

    test('nothing kept yet is zero and clears without an error', () async {
      expect(await store.keptBytes(AudioClipShelf.voicemail), 0);
      await store.forget(AudioClipShelf.voicemail);
      expect(await store.keptBytes(AudioClipShelf.voicemail), 0);
    });

    test('forgetting a kind clears only what is kept of it', () async {
      write('media_cache/vm-1', 100);
      write('just_audio_cache/audio.mp3', 25);
      write('call_recordings/r1.mp3', 7);

      await store.forget(AudioClipShelf.voicemail);

      expect(Directory('${root.path}/media_cache').existsSync(), isFalse);
      expect(Directory('${root.path}/just_audio_cache').existsSync(), isFalse);
      expect(await store.keptBytes(AudioClipShelf.callRecordings), 7);

      await store.forget(AudioClipShelf.callRecordings);
      expect(Directory('${root.path}/call_recordings').existsSync(), isFalse);
    });

    test('a kind with no shelf is not kept, so there is nothing to show for it', () {
      final bare = DeviceAudioClipStore(shelves: {AudioClipShelf.voicemail: root.path});
      expect(bare.keeps(AudioClipShelf.voicemail), isTrue);
      expect(bare.keeps(AudioClipShelf.callRecordings), isFalse);
    });
  });

  group('in a browser', () {
    test('a clip at an address is fetched with its headers and played from memory', () async {
      final asked = <http.Request>[];
      final store = WebAudioClipStore(
        httpClient: MockClient((request) async {
          asked.add(request);
          return http.Response.bytes(mp3, 200, headers: {'content-type': 'audio/wav'});
        }),
      );
      final uri = Uri.parse('https://core.example/api/v1/user/voicemails/1/attachment');

      final source = await store.remote(
        uri: uri,
        headers: {'Authorization': 'Bearer t'},
        place: (shelf: AudioClipShelf.voicemail, cacheKey: 'vm_1', uri: uri),
      );

      expect(asked.single.url, uri);
      expect(asked.single.headers['Authorization'], 'Bearer t');
      // ignore: experimental_member_use
      final held = source as StreamAudioSource;
      expect(await bytesOf(held), mp3);
      expect(await bytesOf(held, 6), [1, 2, 3]);
      // ignore: experimental_member_use
      expect((await held.request()).contentType, 'audio/wav');
    });

    test('a clip the server refuses is an error, not silence', () async {
      final store = WebAudioClipStore(httpClient: MockClient((_) async => http.Response('', 401)));

      await expectLater(
        store.remote(
          uri: Uri.parse('https://core.example/vm'),
          headers: null,
          place: (shelf: null, cacheKey: null, uri: null),
        ),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('nothing is kept in a browser, so the cache settings have nothing of it', () async {
      final store = WebAudioClipStore(httpClient: MockClient((_) async => http.Response('', 200)));
      for (final shelf in AudioClipShelf.values) {
        expect(store.keeps(shelf), isFalse);
        expect(await store.keptBytes(shelf), 0);
      }
    });

    test('a fetched clip plays from memory, each time fetched again, with no waveform and no earpiece', () async {
      final store = WebAudioClipStore(httpClient: MockClient((_) async => http.Response('', 500)));
      var fetches = 0;
      Future<Uint8List> fetch() async {
        fetches++;
        return mp3;
      }

      const place = (shelf: AudioClipShelf.callRecordings, cacheKey: 'r1.mp3', uri: null);
      // ignore: experimental_member_use
      final source = await store.fetched(fetch: fetch, place: place) as StreamAudioSource;
      await store.fetched(fetch: fetch, place: place);

      expect(await bytesOf(source), mp3);
      expect(fetches, 2);
      expect(await store.keptPeaks(place), isNull);
      expect(await store.collectPeaks(source, place: place, length: const Duration(seconds: 3)), isNull);
      expect(store.hasEarpiece, isFalse);
    });
  });
}
