import 'dart:typed_data';

import 'package:api/api.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/repositories/repositories.dart';

class _MockApiClient extends Mock implements WebtritApiClient {}

void main() {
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
    api = _MockApiClient();
    repository = CallRecordingsRepositoryImpl(api, 'token');
  });

  test('a recording of one stream is the MP3 the server sent', () async {
    when(() => api.getUserRecording('token', 'r1')).thenAnswer((_) async => mp3);

    expect(await repository.recording('r1'), mp3);
  });

  // What Core sends for a call with two audio streams: both files are the
  // whole call, the second stream first in the archive.
  test('a ZIP of the streams of one call is its first stream', () async {
    when(() => api.getUserRecording('token', 'r2')).thenAnswer(
      (_) async => zipOf({
        '7F2A_2.mp3': [2, 2],
        '7F2A_1.mp3': [1],
      }),
    );

    expect(await repository.recording('r2'), [1]);
  });
}
