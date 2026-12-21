import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_checks.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  const limits = AttachmentsInfo(
    kinds: ['image', 'video', 'voice', 'audio', 'document'],
    maxCount: 3,
    maxFileSize: 1000,
    maxVideoDurationMs: 60000,
    maxAudioDurationMs: 120000,
  );
  const checks = AttachmentChecks(limits);

  ComposeAttachment picked(
    String id, {
    AttachmentKind kind = AttachmentKind.document,
    int size = 1,
    int? durationMs,
    String? contentType,
  }) {
    return ComposeAttachment(
      id: id,
      kind: kind,
      fileName: id,
      sourcePath: '$id/source',
      file: File('/nowhere/$id/source'),
      size: size,
      durationMs: durationMs,
      contentType: contentType,
    );
  }

  List<List<String>> idsOf(List<List<ComposeAttachment>> messages) => [
    for (final message in messages) [for (final file in message) file.id],
  ];

  group('a picked file', () {
    test('of a kind the conversation does not carry is refused whatever else is true of it', () {
      expect(checks.refusalOf(AttachmentKind.contact, size: 1), AttachmentRefusal.kindNotAllowed);
      expect(checks.refusalOf(AttachmentKind.file, size: 1), AttachmentRefusal.kindNotAllowed);
    });

    test('sent as it is may not be larger than one file of a message', () {
      expect(checks.refusalOf(AttachmentKind.document, size: 1000), isNull);
      expect(checks.refusalOf(AttachmentKind.document, size: 1001), AttachmentRefusal.tooLarge);
      expect(checks.refusalOf(AttachmentKind.audio, size: 1001), AttachmentRefusal.tooLarge);
    });

    test('that is converted before it goes is not judged by the size it was picked at', () {
      expect(checks.refusalOf(AttachmentKind.image, size: 50000), isNull);
      expect(checks.refusalOf(AttachmentKind.video, size: 50000, durationMs: 1000), isNull);
    });

    test('may not last longer than its kind may', () {
      expect(checks.refusalOf(AttachmentKind.video, size: 1, durationMs: 60000), isNull);
      expect(checks.refusalOf(AttachmentKind.video, size: 1, durationMs: 60001), AttachmentRefusal.tooLong);
      expect(checks.refusalOf(AttachmentKind.audio, size: 1, durationMs: 120001), AttachmentRefusal.tooLong);
      expect(checks.refusalOf(AttachmentKind.voice, size: 1, durationMs: 120001), AttachmentRefusal.tooLong);
      // A length the platform did not tell is not a reason to refuse.
      expect(checks.refusalOf(AttachmentKind.video, size: 1), isNull);
    });

    test('is taken where the core sets no limit', () {
      const open = AttachmentChecks(AttachmentsInfo(kinds: ['file', 'video']));

      expect(open.refusalOf(AttachmentKind.file, size: 1 << 40), isNull);
      expect(open.refusalOf(AttachmentKind.video, size: 1, durationMs: 1 << 40), isNull);
    });
  });

  group('the messages picked files go in, where the count alone binds', () {
    test('one, while they are no more than a message carries', () {
      expect(checks.messagesOf([]), [<ComposeAttachment>[]]);
      expect(idsOf(checks.messagesOf([picked('1'), picked('2'), picked('3')])), [
        ['1', '2', '3'],
      ]);
    });

    test('several over that, in the order picked, and with no question', () {
      expect(idsOf(checks.messagesOf([for (final id in '1234567'.split('')) picked(id, size: 1 << 30)])), [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7'],
      ]);
      expect(checks.asksBeforeSplitting, isFalse);
    });

    test('one where the core sets no count', () {
      const open = AttachmentChecks(AttachmentsInfo(kinds: ['image']));

      expect(open.messagesOf(List.generate(40, (i) => picked('$i'))), hasLength(1));
    });

    test('a sound alone goes only converted, and only where a message has a size', () {
      for (final kind in AttachmentKind.values) {
        expect(AttachmentChecks.isConvertedOnly(kind, sized: true), kind == AttachmentKind.audio, reason: '$kind');
        expect(AttachmentChecks.isConvertedOnly(kind, sized: false), isFalse, reason: '$kind');
      }
      expect(checks.goesOnlyConverted(AttachmentKind.audio), checks.limits.maxMessageSize != null);
    });

    test('split by the limits where there are some, and all in one where there are none', () {
      final files = [for (final id in '1234'.split('')) picked(id)];

      expect(idsOf(AttachmentChecks.messagesFor(checks.limits, files)), idsOf(checks.messagesOf(files)));
      expect(idsOf(AttachmentChecks.messagesFor(null, files)), [
        ['1', '2', '3', '4'],
      ]);
    });
  });

  // An SMS or a group: the files go as one MMS, bound by the size of the
  // whole message; what can be is made smaller to fit.
  group('a message bound by its size', () {
    const kinds = ['image', 'video', 'audio', 'voice', 'document', 'contact'];
    const mms = AttachmentChecks(AttachmentsInfo(kinds: kinds, maxCount: 20, maxMessageSize: 500000));

    test('counts a file by the least it can be made, and one that goes as it is by its own size', () {
      // A photo by what the last step of the ladder leaves of one; a small picture by itself.
      expect(AttachmentChecks.floorOf(AttachmentKind.image, size: 5000000), ImageShrinking.floorBytes);
      expect(AttachmentChecks.floorOf(AttachmentKind.image, size: 9000), 9000);
      // A GIF is not re-encoded. An animated WebP is: an operator is not known to carry one.
      expect(AttachmentChecks.floorOf(AttachmentKind.image, size: 300000, contentType: 'image/gif'), 300000);
      expect(
        AttachmentChecks.floorOf(AttachmentKind.image, size: 5000000, contentType: 'image/webp'),
        ImageShrinking.floorBytes,
      );
      // A video and a sound by how long they last.
      expect(
        AttachmentChecks.floorOf(AttachmentKind.video, size: 9000000, durationMs: 20000),
        VideoShrinking.leastBytes(20000),
      );
      expect(
        AttachmentChecks.floorOf(AttachmentKind.audio, size: 2400000, durationMs: 60000),
        AudioEncoding.leastBytes(60000),
      );
      // A picked sound is converted however small it came; a voice message goes as recorded.
      expect(
        AttachmentChecks.floorOf(AttachmentKind.audio, size: 40000, durationMs: 60000),
        AudioEncoding.leastBytes(60000),
      );
      expect(AttachmentChecks.floorOf(AttachmentKind.voice, size: 66000, durationMs: 15000), 66000);
      expect(AttachmentChecks.floorOf(AttachmentKind.document, size: 123), 123);
    });

    test('refuses at the pick only a file that cannot fit a message alone', () {
      expect(mms.refusalOf(AttachmentKind.document, size: 500000), isNull);
      expect(mms.refusalOf(AttachmentKind.document, size: 500001), AttachmentRefusal.tooLarge);
      expect(mms.refusalOf(AttachmentKind.image, size: 20000000), isNull);
      expect(mms.refusalOf(AttachmentKind.image, size: 500001, contentType: 'image/gif'), AttachmentRefusal.tooLarge);
      expect(mms.refusalOf(AttachmentKind.image, size: 20000000, contentType: 'image/webp'), isNull);
      // A video and a sound are refused for their length: no step makes them fit.
      expect(mms.refusalOf(AttachmentKind.video, size: 1, durationMs: 30000), isNull);
      expect(mms.refusalOf(AttachmentKind.video, size: 1, durationMs: 60000), AttachmentRefusal.tooLong);
      expect(mms.refusalOf(AttachmentKind.audio, size: 9000000, durationMs: 180000), isNull);
      expect(mms.refusalOf(AttachmentKind.audio, size: 9000000, durationMs: 600000), AttachmentRefusal.tooLong);
    });

    test('takes a sound only when the device can convert it, whatever its size', () {
      expect(mms.refusalOf(AttachmentKind.audio, size: 2400000, durationMs: 60000), isNull);
      // It would fit as it is, and is refused all the same.
      expect(
        mms.refusalOf(AttachmentKind.audio, size: 20000, durationMs: 60000, convertible: false),
        AttachmentRefusal.formatNotSupported,
      );
      // No length to count its size from.
      expect(mms.refusalOf(AttachmentKind.audio, size: 20000), AttachmentRefusal.formatNotSupported);
      // A voice message is in the form already, and a chat takes any sound as it is.
      expect(mms.refusalOf(AttachmentKind.voice, size: 66000, durationMs: 15000, convertible: false), isNull);
      expect(checks.refusalOf(AttachmentKind.audio, size: 500, convertible: false), isNull);
    });

    test('holds as many files as fit it at their smallest', () {
      final fit = 500000 ~/ ImageShrinking.floorBytes;
      final photos = [for (var i = 0; i < fit + 1; i++) picked('p$i', kind: AttachmentKind.image, size: 4000000)];

      // As many photos as the reserve kept for each lets in, and the next begins another message.
      expect(mms.messagesOf(photos.take(fit).toList()), hasLength(1));
      expect(mms.messagesOf(photos).map((message) => message.length), [fit, 1]);
      expect(mms.asksBeforeSplitting, isTrue);
    });

    test('is followed by another once the next file would not fit, the order kept', () {
      final files = [
        picked('doc', size: 300000),
        picked('photo', kind: AttachmentKind.image, size: 4000000),
        picked('song', kind: AttachmentKind.audio, size: 2400000, durationMs: 90000),
        picked('pdf', size: 200000),
        picked('clip', kind: AttachmentKind.video, size: 9000000, durationMs: 30000),
      ];

      // The document, the photo's reserve and the sound at its least pass 500000 together.
      expect(idsOf(mms.messagesOf(files)), [
        ['doc', 'photo'],
        ['song', 'pdf'],
        ['clip'],
      ]);
    });

    test('is followed by another past its count as well', () {
      const two = AttachmentChecks(AttachmentsInfo(kinds: kinds, maxCount: 2, maxMessageSize: 500000));

      expect(idsOf(two.messagesOf([picked('a'), picked('b'), picked('c')])), [
        ['a', 'b'],
        ['c'],
      ]);
    });
  });
}
