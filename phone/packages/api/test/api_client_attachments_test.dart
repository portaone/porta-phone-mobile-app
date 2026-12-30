import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

void main() {
  const authority = 'demo.webtrit.com';
  const token = 'token_1';
  final fileBytes = List<int>.generate(3000, (i) => i % 251);

  const stored = {
    'id': '3f0c2b9e-7c1d-4b0e-9a55-0d2a6f1e8c11',
    'position': 0,
    'kind': 'image',
    'status': 'ready',
    'file_name': 'a.jpg',
    'content_type': 'image/jpeg',
    'size': 3000,
    'metadata': {'width': 1080, 'height': 1920, 'duration_ms': null, 'preview': null, 'waveform': null},
    'thumbnail': {'content_type': 'image/jpeg', 'width': 180, 'height': 320},
  };

  WebtritApiClient clientOver(Future<Response> Function(Request request) handler) {
    return WebtritApiClient.inner(Uri.https(authority), '', httpClient: MockClient(handler));
  }

  Future<Attachment> upload(
    WebtritApiClient client, {
    void Function(int sent, int total)? onProgress,
    Future<void>? cancel,
    Stream<List<int>> Function()? openFile,
    Duration idleTimeout = WebtritApiClient.uploadIdleTimeout,
    Duration answerTimeout = WebtritApiClient.uploadAnswerTimeout,
  }) {
    return client.uploadAttachment(
      token,
      // Three chunks, so progress is told more than once.
      openFile:
          openFile ??
          () =>
              Stream.fromIterable([fileBytes.sublist(0, 1000), fileBytes.sublist(1000, 2000), fileBytes.sublist(2000)]),
      fileLength: fileBytes.length,
      fileName: 'a.jpg',
      contentType: 'image/jpeg',
      kind: 'image',
      thumbnail: const AttachmentUploadThumbnail(bytes: [0xFF, 0xD8, 0xFF, 0xD9], width: 180, height: 320),
      metadata: const {'width': 1080, 'height': 1920},
      onProgress: onProgress,
      cancel: cancel,
      idleTimeout: idleTimeout,
      answerTimeout: answerTimeout,
    );
  }

  group('uploadAttachment', () {
    test('sends the file, its thumbnail and what is said of it as one form, and reads the stored attachment', () async {
      late Request seen;
      final client = clientOver((request) async {
        seen = request;
        return Response(jsonEncode(stored), 201, headers: const {'content-type': 'application/json'});
      });
      final progress = <int>[];

      final attachment = await upload(client, onProgress: (sent, total) => progress.add(sent));

      expect(seen.method, 'POST');
      expect(seen.url.path, '/api/v1/user/attachments');
      expect(seen.headers['authorization'], 'Bearer $token');
      expect(seen.headers['content-type'], startsWith('multipart/form-data'));
      final body = latin1.decode(seen.bodyBytes);
      expect(body, contains('name="kind"'));
      expect(body, contains('name="file_name"'));
      expect(body, contains('name="thumbnail_width"'));
      expect(body, contains('name="thumbnail_height"'));
      expect(body, contains('{"width":1080,"height":1920}'));
      expect(body, contains('name="thumbnail"; filename="thumbnail.jpg"'));
      expect(body, contains('name="file"; filename="a.jpg"'));
      expect(progress, [1000, 2000, 3000]);

      expect(attachment.id, stored['id']);
      expect(attachment.kind, 'image');
      expect(attachment.metadata.width, 1080);
      expect(attachment.thumbnail?.height, 320);
    });

    test('a file too large is named, by its code and by the bare status of a proxy', () async {
      final byCode = clientOver((_) async => Response(jsonEncode({'code': 'attachment_too_large'}), 413));
      final byStatus = clientOver((_) async => Response('<html>Request Entity Too Large</html>', 413));

      await expectLater(upload(byCode), throwsA(isA<AttachmentTooLargeException>()));
      await expectLater(upload(byStatus), throwsA(isA<AttachmentTooLargeException>()));
    });

    test(
      'unsent uploads too large together are not taken for a file too large, though the status is the same',
      () async {
        final client = clientOver((_) async => Response(jsonEncode({'code': 'pending_uploads_too_large'}), 413));

        await expectLater(
          upload(client),
          throwsA(
            isA<AttachmentRejectedException>().having((e) => e.errorCode, 'errorCode', 'pending_uploads_too_large'),
          ),
        );
      },
    );

    test('a refused thumbnail or metadata is named with its code', () async {
      for (final code in ['invalid_thumbnail', 'invalid_metadata']) {
        final client = clientOver((_) async => Response(jsonEncode({'code': code}), 422));

        await expectLater(
          upload(client),
          throwsA(isA<AttachmentRejectedException>().having((e) => e.errorCode, 'errorCode', code)),
        );
      }
    });

    test('an instance without a file store is named', () async {
      final client = clientOver((_) async => Response(jsonEncode({'code': 'attachments_not_supported'}), 501));

      await expectLater(upload(client), throwsA(isA<AttachmentsNotSupportedException>()));
    });

    test('a server error is a plain failure with its status, for the caller to count', () async {
      final client = clientOver((_) async => Response(jsonEncode({'code': 'internal_server_error'}), 500));

      await expectLater(upload(client), throwsA(isA<RequestFailure>().having((e) => e.statusCode, 'statusCode', 500)));
    });

    test('a core that takes no more uploads for now is named, with the wait it asks for', () async {
      final withWait = clientOver(
        (_) async => Response(jsonEncode({'code': 'uploads_busy'}), 503, headers: const {'retry-after': '30'}),
      );
      final withoutWait = clientOver((_) async => Response(jsonEncode({'code': 'uploads_busy'}), 503));
      // A date, which the header may also carry, is not read.
      final withDate = clientOver(
        (_) async => Response(
          jsonEncode({'code': 'uploads_busy'}),
          503,
          headers: const {'retry-after': 'Wed, 21 Oct 2026 07:28:00 GMT'},
        ),
      );

      await expectLater(
        upload(withWait),
        throwsA(
          isA<AttachmentUploadsBusyException>().having((e) => e.retryAfter, 'retryAfter', const Duration(seconds: 30)),
        ),
      );
      await expectLater(
        upload(withoutWait),
        throwsA(isA<AttachmentUploadsBusyException>().having((e) => e.retryAfter, 'retryAfter', isNull)),
      );
      await expectLater(
        upload(withDate),
        throwsA(isA<AttachmentUploadsBusyException>().having((e) => e.retryAfter, 'retryAfter', isNull)),
      );
    });

    test('a 503 without that code stays a plain failure, for the caller to count', () async {
      final client = clientOver((_) async => Response('<html>Service Unavailable</html>', 503));

      await expectLater(
        upload(client),
        throwsA(
          isA<RequestFailure>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e, 'type', isNot(isA<AttachmentUploadsBusyException>())),
        ),
      );
    });

    test('an upload whose file stops going out is ended as timed out', () async {
      final file = StreamController<List<int>>();
      addTearDown(file.close);
      final client = clientOver((request) async => Response(jsonEncode(stored), 201));

      final uploading = upload(
        client,
        // One part goes, and then nothing: a connection that takes no more.
        openFile: () {
          file.add(fileBytes.sublist(0, 1000));
          return file.stream;
        },
        idleTimeout: const Duration(milliseconds: 50),
      );

      await expectLater(uploading, throwsA(isA<TimeoutException>()));
    });

    test('an upload whose answer does not come is ended as timed out, by the wait for the answer', () async {
      final client = clientOver((request) async {
        await Future<void>.delayed(const Duration(seconds: 5));
        return Response(jsonEncode(stored), 201);
      });
      final watch = Stopwatch()..start();

      await expectLater(
        upload(client, idleTimeout: const Duration(seconds: 30), answerTimeout: const Duration(milliseconds: 50)),
        throwsA(isA<TimeoutException>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('an upload that goes on is not ended by the time between its parts, however long it takes', () async {
      final client = clientOver((request) async => Response(jsonEncode(stored), 201));

      Stream<List<int>> slowly() async* {
        for (var from = 0; from < fileBytes.length; from += 1000) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          yield fileBytes.sublist(from, from + 1000);
        }
      }

      // Longer in all than the limit, never that long between two parts.
      final attachment = await upload(client, openFile: slowly, idleTimeout: const Duration(milliseconds: 100));

      expect(attachment.id, stored['id']);
    });

    test('an upload called off ends as cancelled, not as a failure of the request', () async {
      final cancel = Completer<void>();
      final client = clientOver((request) async {
        cancel.complete();
        // The answer never comes: the caller has left.
        await Future<void>.delayed(const Duration(seconds: 5));
        return Response('', 500);
      });

      await expectLater(upload(client, cancel: cancel.future), throwsA(isA<AttachmentUploadCancelledException>()));
    });
  });

  group('getAttachmentLinks', () {
    test('asks for the ids and reads the links in the order answered', () async {
      late Request seen;
      final client = clientOver((request) async {
        seen = request;
        return Response(
          jsonEncode({
            'links': [
              {
                'id': 'a',
                'url': 'https://core.example/api/v1/attachments/a?token=t',
                'thumbnail_url': null,
                'expires_at': '2026-12-17T13:00:00Z',
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      });

      final links = await client.getAttachmentLinks(token, ['a', 'gone']);

      expect(seen.url.path, '/api/v1/user/attachments/links');
      expect(jsonDecode(seen.body), {
        'ids': ['a', 'gone'],
      });
      expect(links.single.id, 'a');
      expect(links.single.thumbnailUrl, isNull);
      expect(links.single.expiresAt, DateTime.utc(2026, 12, 17, 13));
    });

    test('the links are not logged, even where the detail level is', () async {
      final client = clientOver((request) async {
        return Response(
          jsonEncode({
            'links': [
              {
                'id': 'a',
                'url': 'https://core.example/api/v1/attachments/a?token=secret_link_token',
                'thumbnail_url': 'https://core.example/api/v1/attachments/a/thumbnail?token=secret_link_token',
                'expires_at': '2026-12-17T13:00:00Z',
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      });
      hierarchicalLoggingEnabled = true;
      final logger = Logger('WebtritApiClient');
      final level = logger.level;
      logger.level = Level.ALL;
      final records = <String>[];
      final listening = logger.onRecord.listen((record) => records.add(record.message));
      addTearDown(() async {
        await listening.cancel();
        logger.level = level;
      });

      final links = await client.getAttachmentLinks(token, ['a']);

      expect(links.single.url, contains('secret_link_token'));
      expect(records, isNotEmpty);
      expect(records.where((message) => message.contains('secret_link_token')), isEmpty);
    });
  });

  group('models', () {
    test('a kind and a status this client does not know pass through as they came', () {
      final attachment = Attachment.fromJson({...stored, 'kind': 'hologram', 'status': 'levitating', 'metadata': null});

      expect(attachment.kind, 'hologram');
      expect(attachment.status, 'levitating');
      expect(attachment.metadata.width, isNull);
    });

    test('system-info: what a chat message may carry is read from core.messaging.chat.attachments', () {
      SystemInfo info(Object? chat) => SystemInfo.fromJson({
        'core': {
          'version': '1.5.2',
          'messaging': {'chat': chat},
        },
        'postgres': {'version': '15.0'},
      });

      final attachments = info({
        'attachments': {
          'kinds': ['image', 'hologram'],
          'max_count': 10,
          'max_file_size': 209715200,
          'max_message_size': null,
          'encoding': {
            'image': {'max_side': 2048, 'quality': 80},
          },
        },
      }).core.messaging!.chat!.attachments!;

      expect(attachments.kinds, ['image', 'hologram']);
      expect(attachments.maxCount, 10);
      expect(attachments.maxMessageSize, isNull);
      expect(attachments.encoding!.image!.maxSide, 2048);
      expect(attachments.encoding!.video, isNull);

      // No file store: the block is null, and so is one that cannot be read.
      expect(info({'attachments': null}).core.messaging!.chat!.attachments, isNull);
      expect(info({'attachments': 'yes'}).core.messaging!.chat!.attachments, isNull);
      expect(info(null).core.messaging!.chat, isNull);
    });

    test('system-info: what an SMS and a group message may carry is read beside the rest of each kind', () {
      SystemInfo info(Map<String, Object?> messaging) => SystemInfo.fromJson({
        'core': {'version': '1.5.2', 'messaging': messaging},
        'postgres': {'version': '15.0'},
      });
      const mms = {
        'kinds': ['image', 'video', 'contact'],
        'max_count': 10,
        'max_file_size': null,
        'max_message_size': 512000,
        'toll_free_max_message_size': 400000,
        'max_video_duration_ms': 60000,
        'max_audio_duration_ms': null,
        'encoding': null,
      };

      final messaging = info({
        'sms': {'toll_free_senders': true, 'attachments': mms},
        'group_mms': {'available': true, 'max_recipients': 9, 'attachments': mms},
      }).core.messaging!;

      expect(messaging.sms!.attachments!.maxMessageSize, 512000);
      expect(messaging.sms!.attachments!.tollFreeMaxMessageSize, 400000);
      expect(messaging.sms!.attachments!.maxFileSize, isNull);
      expect(messaging.sms!.attachments!.encoding, isNull);
      expect(messaging.sms!.tollFreeSenders, isTrue);
      expect(messaging.groupMms!.attachments!.kinds, ['image', 'video', 'contact']);
      expect(messaging.groupMms!.maxRecipients, 9);

      // A provider that sends no MMS: null. A block that cannot be read takes
      // the files away and leaves the kind as it was.
      final without = info({
        'sms': {'toll_free_senders': false, 'attachments': null},
        'group_mms': {'available': true, 'max_recipients': 9, 'attachments': 'yes'},
      }).core.messaging!;
      expect(without.sms!.attachments, isNull);
      expect(without.sms!.tollFreeSenders, isFalse);
      expect(without.groupMms!.attachments, isNull);
      expect(without.groupMms!.available, isTrue);
    });
  });
}
