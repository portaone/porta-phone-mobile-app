import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:webtrit_phone/features/messaging/utils/thumbhash.dart';

void main() {
  /// A JPEG of [width] by [height] with a gradient, as a thumbnail is.
  Uint8List jpeg(int width, int height) {
    final image = img.Image(width: width, height: height);
    for (final pixel in image) {
      pixel
        ..r = pixel.x * 255 ~/ width
        ..g = pixel.y * 255 ~/ height
        ..b = 128;
    }
    return img.encodeJpg(image, quality: 70);
  }

  test('a thumbnail gives a preview short enough for the core, and the preview draws', () async {
    for (final (width, height) in const [(320, 240), (180, 320), (320, 320)]) {
      final preview = await AttachmentPreview.of(jpeg(width, height));

      expect(preview, isNotNull);
      // The core takes a preview of at most 64 characters.
      expect(preview!.length, lessThanOrEqualTo(64));
      expect(base64.decode(preview), isNotEmpty);
      final image = AttachmentPreview.imageOf(preview);
      expect(image, isA<MemoryImage>());
      // Decoded for real: an image the engine refuses draws as an error, not as a blur.
      final codec = await ui.instantiateImageCodec((image! as MemoryImage).bytes);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, greaterThan(0));
      expect(frame.image.height, greaterThan(0));
    }
  });

  test('what is not a picture gives no preview, and the message goes without', () async {
    expect(await AttachmentPreview.of(Uint8List.fromList([1, 2, 3])), isNull);
    expect(await AttachmentPreview.of(Uint8List(0)), isNull);
  });

  test('what a sender put in place of a preview is not trusted to be one', () {
    expect(AttachmentPreview.imageOf(null), isNull);
    expect(AttachmentPreview.imageOf(''), isNull);
    expect(AttachmentPreview.imageOf('not base64 at all !!'), isNull);
    expect(AttachmentPreview.imageOf(base64.encode([1, 2])), isNull);
  });
}
