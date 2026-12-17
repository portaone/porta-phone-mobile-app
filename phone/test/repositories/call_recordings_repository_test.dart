import 'dart:io';
import 'dart:typed_data';

import 'package:api/api.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as path;

import 'package:webtrit_phone/repositories/repositories.dart';

class _MockApiClient extends Mock implements WebtritApiClient {}

void main() {
  late Directory cache;
  late _MockApiClient api;
  late CallRecordingsRepository repository;

  final mp3 = Uint8List.fromList([0x49, 0x44, 0x33, 4, 0, 0, 1, 2, 3]);

  Uint8List zipOf(Map<String, List<int>> files) {
    final archive = Archive();
    for (final MapEntry(:key, :value) in files.entries) {
      archive.add(ArchiveFile.bytes(key, value));
    }
    return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
  }

  setUp(() {
    cache = Directory.systemTemp.createTempSync('recordings');
    api = _MockApiClient();
    repository = CallRecordingsRepositoryImpl(api, 'token', cacheBasePath: cache.path);
  });

  tearDown(() => cache.deleteSync(recursive: true));

  test('one recording is one file, fetched once', () async {
    when(() => api.getUserRecording('token', 'r1')).thenAnswer((_) async => mp3);

    final file = await repository.file('r1');
    final again = await repository.file('r1');

    expect(path.extension(file.path), '.mp3');
    expect(file.readAsBytesSync(), mp3);
    expect(again.path, file.path);
    verify(() => api.getUserRecording('token', 'r1')).called(1);
  });

  // What Core sends for a call with two audio streams: both files are the
  // whole call, the second stream first in the archive.
  test('a ZIP of the streams of one call plays the first stream', () async {
    when(() => api.getUserRecording('token', 'r2')).thenAnswer(
      (_) async => zipOf({
        '7F2A_2.mp3': [2, 2],
        '7F2A_1.mp3': [1],
      }),
    );

    final file = await repository.file('r2');

    expect(file.readAsBytesSync(), [1]);
    expect(path.extension(file.path), '.mp3');
  });

  test('a press while the recording is still coming waits for the same fetch', () async {
    when(() => api.getUserRecording('token', 'r3')).thenAnswer((_) async => mp3);

    final both = await Future.wait([repository.file('r3'), repository.file('r3')]);

    expect(both.first.path, both.last.path);
    verify(() => api.getUserRecording('token', 'r3')).called(1);
  });

  test('a fetch that failed leaves nothing behind and is tried again', () async {
    var calls = 0;
    when(() => api.getUserRecording('token', 'r4')).thenAnswer((_) async {
      if (calls++ == 0) throw const SocketException('offline');
      return mp3;
    });

    await expectLater(repository.file('r4'), throwsA(isA<SocketException>()));
    expect(cache.listSync(recursive: true), isEmpty);

    expect((await repository.file('r4')).readAsBytesSync(), mp3);
  });

  test('an id with separators stays a name inside the cache', () async {
    when(() => api.getUserRecording('token', '../x/1')).thenAnswer((_) async => mp3);

    final file = await repository.file('../x/1');

    expect(path.isWithin(cache.path, file.path), isTrue);
    expect(path.isWithin(cache.path, repository.peaksFile('../x/1').path), isTrue);
  });
}
