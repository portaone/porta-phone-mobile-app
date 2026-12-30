import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:api/api.dart' as api;
import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../features/messaging/attachments_fixtures.dart';

/// How `AttachmentsOutboxRepository.upload` reads the core's answer: a
/// refusal fails the file for good, a lost connection costs nothing, and the
/// rest is a passing fault the worker counts. Run over the real API client,
/// so a change on either side of the translation is seen here.
void main() {
  late AppDatabase db;
  late Directory root;
  late File prepared;
  late File thumbnail;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    root = Directory.systemTemp.createTempSync('attachments_outbox_upload_test_');
    prepared = File('${root.path}/prepared.jpg')..writeAsBytesSync(List.filled(300, 1));
    thumbnail = File('${root.path}/thumbnail.jpg')..writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xD9]);
  });

  tearDown(() async {
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  AttachmentsOutboxRepository repositoryOver(Future<http.Response> Function(http.Request request) handler) {
    return AttachmentsOutboxRepository(
      appDatabase: db,
      apiClient: api.WebtritApiClient.inner(Uri.parse('http://core.test'), '', httpClient: MockClient(handler)),
      token: 'token',
      filesPath: '${root.path}/outbox',
      attachmentsRepository: attachmentsRepositoryAt('${root.path}/cache'),
    );
  }

  OutboxAttachment picture({int? thumbnailWidth = 180, int? thumbnailHeight = 320}) => OutboxAttachment(
    id: 'f1',
    position: 0,
    kind: AttachmentKind.image,
    fileName: 'photo.jpg',
    sourcePath: 'f1/source.jpg',
    preparedPath: 'f1/prepared.jpg',
    contentType: 'image/jpeg',
    width: 1080,
    height: 1920,
    thumbnailWidth: thumbnailWidth,
    thumbnailHeight: thumbnailHeight,
    createdAt: DateTime(2026, 12, 18),
  );

  Future<String> upload(AttachmentsOutboxRepository files, OutboxAttachment file) {
    return files.upload(file, prepared: prepared, thumbnail: thumbnail);
  }

  http.Response answer(int status, [Object? body]) =>
      http.Response(body == null ? '' : jsonEncode(body), status, headers: const {'content-type': 'application/json'});

  const stored = {
    'id': 'core-1',
    'kind': 'image',
    'status': 'ready',
    'file_name': 'photo.jpg',
    'content_type': 'image/jpeg',
    'size': 300,
    'metadata': {'width': 1080, 'height': 1920, 'duration_ms': null, 'preview': null, 'waveform': null},
  };

  Matcher refusedWith(String code) => throwsA(isA<AttachmentUploadRefused>().having((e) => e.code, 'code', code));

  test('a file too large is a refusal for its size', () async {
    final files = repositoryOver((_) async => answer(413, {'code': 'attachment_too_large'}));

    await expectLater(upload(files, picture()), refusedWith('attachment_too_large'));
  });

  test('unsent uploads too large together are a refusal of their own, not one for the size of the file', () async {
    final files = repositoryOver((_) async => answer(413, {'code': 'pending_uploads_too_large'}));

    await expectLater(upload(files, picture()), refusedWith('pending_uploads_too_large'));
  });

  test('a refused part is a refusal with the core code', () async {
    for (final code in ['invalid_thumbnail', 'invalid_metadata']) {
      final files = repositoryOver((_) async => answer(422, {'code': code}));

      await expectLater(upload(files, picture()), refusedWith(code));
    }
  });

  test('a 422 with no code the core words is a passing fault, not a refusal', () async {
    // The core words every refusal of an upload; a bare 422 comes from
    // something on the way, and the API client gives it no meaning.
    final files = repositoryOver((_) async => answer(422, const <String, Object>{}));

    await expectLater(
      upload(files, picture()),
      throwsA(isNot(anyOf(isA<AttachmentUploadRefused>(), isA<AttachmentUploadLost>()))),
    );
  });

  test('an instance without a file store is a refusal', () async {
    final files = repositoryOver((_) async => answer(501, {'code': 'attachments_not_supported'}));

    await expectLater(upload(files, picture()), refusedWith('attachments_not_supported'));
  });

  test('a core that takes no uploads for now is said apart, with the wait it asks for', () async {
    final files = repositoryOver(
      (_) async => http.Response(jsonEncode({'code': 'uploads_busy'}), 503, headers: const {'retry-after': '30'}),
    );

    await expectLater(
      upload(files, picture()),
      throwsA(isA<AttachmentUploadBusy>().having((e) => e.retryAfter, 'retryAfter', const Duration(seconds: 30))),
    );
  });

  test('a connection that breaks is lost, not refused and not counted', () async {
    final files = repositoryOver((_) async => throw http.ClientException('Connection reset by peer'));

    await expectLater(upload(files, picture()), throwsA(isA<AttachmentUploadLost>()));
  });

  test('a server fault is neither a refusal nor a lost connection: the worker counts it', () async {
    final files = repositoryOver((_) async => answer(500, {'code': 'internal_server_error'}));

    await expectLater(
      upload(files, picture()),
      throwsA(isNot(anyOf(isA<AttachmentUploadRefused>(), isA<AttachmentUploadLost>()))),
    );
  });

  test('sends the thumbnail only where both its sides are known, and what is known of the file', () async {
    final bodies = <String>[];
    final files = repositoryOver((request) async {
      bodies.add(latin1.decode(request.bodyBytes));
      return answer(201, stored);
    });

    expect(await upload(files, picture()), 'core-1');
    expect(await upload(files, picture(thumbnailHeight: null)), 'core-1');

    expect(bodies[0], contains('name="thumbnail"'));
    expect(bodies[0], contains('{"width":1080,"height":1920}'));
    expect(bodies[1], isNot(contains('name="thumbnail"')));
  });

  test('a voice message sends its length and its waveform', () async {
    late String body;
    final files = repositoryOver((request) async {
      body = latin1.decode(request.bodyBytes);
      return answer(201, {...stored, 'kind': 'voice'});
    });
    final voice = OutboxAttachment(
      id: 'v1',
      position: 0,
      kind: AttachmentKind.voice,
      fileName: 'voice.m4a',
      sourcePath: 'v1/source.m4a',
      preparedPath: 'v1/source.m4a',
      contentType: 'audio/mp4',
      durationMs: 4200,
      waveform: 'AAEC',
      createdAt: DateTime(2026, 12, 18),
    );

    await files.upload(voice, prepared: prepared);

    expect(body, contains('"duration_ms":4200'));
    expect(body, contains('"waveform":"AAEC"'));
    expect(body, contains('name="kind"'));
    expect(body, contains('voice'));
    expect(body, isNot(contains('name="thumbnail"')));
  });
}
