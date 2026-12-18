import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/mappers/mappers.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  Map<String, dynamic> message(Object? attachments) => {
    'id': 1,
    'idempotency_key': 'k1',
    'sender_id': 'peer',
    'chat_id': 7,
    'content': '',
    'created_at': '2026-12-17T10:00:00Z',
    'updated_at': '2026-12-17T10:00:00Z',
    'attachments': ?attachments,
  };

  const picture = {
    'id': 'a',
    'position': 1,
    'kind': 'image',
    'status': 'ready',
    'file_name': 'IMG_0042.jpg',
    'content_type': 'image/jpeg',
    'size': 482113,
    'metadata': {'width': 1080, 'height': 1920, 'duration_ms': null, 'preview': null, 'waveform': null},
    'thumbnail': {'content_type': 'image/jpeg', 'width': 180, 'height': 320},
  };

  test('a message carries its attachments in the order of their position', () {
    final read = ChatMessagePhxMapper.fromMap(
      message([
        picture,
        {'id': 'b', 'position': 0, 'kind': 'file', 'status': 'ready', 'metadata': null, 'thumbnail': null},
      ]),
    ).attachments;

    expect(read.map((a) => a.id), ['b', 'a']);
    final a = read.last;
    expect((a.kind, a.status), (AttachmentKind.image, AttachmentStatus.ready));
    expect((a.width, a.height, a.size, a.fileName), (1080, 1920, 482113, 'IMG_0042.jpg'));
    expect((a.hasThumbnail, a.thumbnailWidth, a.thumbnailHeight), (true, 180, 320));
    expect(a.aspectRatio, closeTo(1080 / 1920, 0.0001));
    expect(read.first.hasThumbnail, isFalse);
  });

  test('a kind and a status this build does not know are kept as they came and shown as a file and a placeholder', () {
    final unknown = ChatMessagePhxMapper.fromMap(
      message([
        {...picture, 'kind': 'hologram', 'status': 'levitating'},
      ]),
    ).attachments.single;

    expect((unknown.kindName, unknown.statusName), ('hologram', 'levitating'));
    expect((unknown.kind, unknown.status), (AttachmentKind.file, AttachmentStatus.unknown));
  });

  test('each status of the core is told apart', () {
    expect(AttachmentStatus.of('importing'), AttachmentStatus.importing);
    expect(AttachmentStatus.of('import_failed'), AttachmentStatus.importFailed);
    expect(AttachmentStatus.of('processing'), AttachmentStatus.processing);
    expect(AttachmentStatus.of('processing_failed'), AttachmentStatus.processingFailed);
    expect(AttachmentStatus.of('ready'), AttachmentStatus.ready);
  });

  test('a core that sends no attachments, and a deleted message, have none', () {
    expect(ChatMessagePhxMapper.fromMap(message(null)).attachments, isEmpty);
    expect(ChatMessagePhxMapper.fromMap(message(const [])).attachments, isEmpty);
  });

  test('an entry that cannot be read is left out, the message and the others stay', () {
    final read = ChatMessagePhxMapper.fromMap(
      message([
        'nonsense',
        {'position': 0, 'kind': 'image'},
        picture,
      ]),
    ).attachments;

    expect(read.map((a) => a.id), ['a']);
  });
}
