import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/models/animated_picture.dart';

void main() {
  /// The head of a WebP: the container, then the first chunk [chunk] of
  /// [size] bytes that begins with [payload].
  List<int> webp(String chunk, {int size = 10, List<int> payload = const []}) => [
    ...'RIFF'.codeUnits, 0x40, 0, 0, 0, ...'WEBP'.codeUnits, //
    ...chunk.codeUnits, size, 0, 0, 0, ...payload,
  ];

  group('the type a picture is sent under as it came, by the head of its file', () {
    test('is that of a GIF for either of its versions, of one frame or many', () {
      expect(AnimatedPicture.contentTypeOf('GIF89a'.codeUnits), 'image/gif');
      expect(AnimatedPicture.contentTypeOf('GIF87a'.codeUnits), 'image/gif');
    });

    test('is that of a WebP only in the extended form with the animation flag', () {
      // The flags: 0x02 is the animation; 0x10 an alpha channel, 0x08 EXIF.
      expect(AnimatedPicture.contentTypeOf(webp('VP8X', payload: [0x02, 0, 0, 0])), 'image/webp');
      expect(AnimatedPicture.contentTypeOf(webp('VP8X', payload: [0x12, 0, 0, 0])), 'image/webp');
      // Exactly as much of the head as is asked for.
      expect(webp('VP8X', payload: [0x02]), hasLength(AnimatedPicture.headLength));
      expect(AnimatedPicture.contentTypeOf(webp('VP8X', payload: [0x02])), 'image/webp');
    });

    test('is none for a WebP that does not move: extended without the flag, plain lossy, lossless', () {
      expect(AnimatedPicture.contentTypeOf(webp('VP8X', payload: [0x00, 0, 0, 0])), isNull);
      expect(AnimatedPicture.contentTypeOf(webp('VP8X', payload: [0x18, 0, 0, 0])), isNull);
      // The byte where the flags would be has the bit set in both: it is not read as flags.
      expect(AnimatedPicture.contentTypeOf(webp('VP8 ', size: 0x18, payload: [0x32, 0x01, 0x00])), isNull);
      expect(AnimatedPicture.contentTypeOf(webp('VP8L', size: 0x0E, payload: [0x2F, 0x01, 0x40])), isNull);
    });

    test('is none for a file too short to tell, and for one of another container', () {
      expect(AnimatedPicture.contentTypeOf(const []), isNull);
      expect(AnimatedPicture.contentTypeOf('GIF'.codeUnits), isNull);
      expect(AnimatedPicture.contentTypeOf(webp('VP8X')), isNull);
      expect(AnimatedPicture.contentTypeOf('RIFF'.codeUnits), isNull);
      // A sound in the same container.
      expect(
        AnimatedPicture.contentTypeOf([
          ...'RIFF'.codeUnits, 0x40, 0, 0, 0, ...'WAVE'.codeUnits, ...'VP8X'.codeUnits, 10, 0, 0, 0, 0x02, //
        ]),
        isNull,
      );
    });

    test('is none for a JPEG and a PNG', () {
      expect(
        AnimatedPicture.contentTypeOf([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, ...'JFIF'.codeUnits, 0, 1, 2, 0, 0]),
        isNull,
      );
      expect(AnimatedPicture.contentTypeOf([0x89, ...'PNG'.codeUnits, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x0D]), isNull);
    });
  });

  test('a picture may move by its type where that is of a GIF or a WebP, however it is written', () {
    expect(AnimatedPicture.mayMove('image/gif'), isTrue);
    expect(AnimatedPicture.mayMove('image/webp'), isTrue);
    expect(AnimatedPicture.mayMove('IMAGE/WebP'), isTrue);
    expect(AnimatedPicture.mayMove('image/jpeg'), isFalse);
    expect(AnimatedPicture.mayMove('image/png'), isFalse);
    expect(AnimatedPicture.mayMove(null), isFalse);
  });
}
