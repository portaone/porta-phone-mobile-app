import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/services/attachment_preparer.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  group('the step of a ladder taken for a ceiling', () {
    test('is the first whose file is within it, each file made being measured', () async {
      final made = <int>[];
      final sizes = {2048: 447000, 1600: 205000, 1280: 114000, 1024: 72000, 800: 43000, 640: 27000};

      final step = await AttachmentPreparer.stepWithin<ImageEncoding>(100000, ImageEncoding.steps, (step) async {
        made.add(step.maxSide);
        return sizes[step.maxSide]!;
      });

      expect(step, const ImageEncoding(maxSide: 1024, quality: 60));
      // Nothing is made past the step that fits.
      expect(made, [2048, 1600, 1280, 1024]);
    });

    test('is none when even the last is over: the floor is not gone under', () async {
      final step = await AttachmentPreparer.stepWithin<ImageEncoding>(
        20000,
        ImageEncoding.steps,
        (step) async => 27000,
      );

      expect(step, isNull);
    });

    test('begins where it is told to', () async {
      final made = <ImageEncoding>[];
      final first = ImageEncoding.firstTryFor(bytes: 100000, longestSide: 4032);

      await AttachmentPreparer.stepWithin<ImageEncoding>(100000, ImageEncoding.tries.skip(first), (step) async {
        made.add(step);
        return 90000;
      });

      expect(made, [const ImageEncoding(maxSide: 1600, quality: 60)]);
    });

    test('a photo a little over a step keeps its side at the quality below, not half its size', () async {
      // The photo of the run: 500021 bytes at 2048 and quality 80 against 498750.
      final sizes = {(2048, 80): 500021, (2048, 70): 370000, (1600, 70): 235490};
      final made = <ImageEncoding>[];

      final taken = await AttachmentPreparer.stepWithin<ImageEncoding>(498750, ImageEncoding.tries, (step) async {
        made.add(step);
        return sizes[(step.maxSide, step.quality)]!;
      });

      expect(taken, const ImageEncoding(maxSide: 2048, quality: 70));
      expect(made, hasLength(2));
    });
  });

  group('the quality handed to the encoder of iOS', () {
    test('is the measured one at the qualities the app uses', () {
      expect(
        [
          for (final quality in [80, 70, 60, 50, 40]) AttachmentPreparer.iosQualityFor(quality),
        ],
        [55, 46, 40, 34, 30],
      );
      // Every step of a picture for a message with a size is a measured point.
      for (final step in ImageEncoding.tries) {
        expect(AttachmentPreparer.iosQualityFor(step.quality), lessThan(step.quality));
      }
    });

    test('goes straight between the measured points, and on to the ends of the scale outside them', () {
      expect(AttachmentPreparer.iosQualityFor(75), 51);
      expect(AttachmentPreparer.iosQualityFor(45), 32);
      expect(AttachmentPreparer.iosQualityFor(20), 15);
      expect(AttachmentPreparer.iosQualityFor(10), 8);
      expect(AttachmentPreparer.iosQualityFor(90), 78);
      expect(AttachmentPreparer.iosQualityFor(0), 0);
      expect(AttachmentPreparer.iosQualityFor(100), 100);
      expect(AttachmentPreparer.iosQualityFor(140), 100);
      expect(AttachmentPreparer.iosQualityFor(-5), 0);
    });

    test('never falls as the quality asked rises', () {
      for (var quality = 1; quality <= 100; quality++) {
        expect(
          AttachmentPreparer.iosQualityFor(quality),
          greaterThanOrEqualTo(AttachmentPreparer.iosQualityFor(quality - 1)),
        );
      }
    });
  });

  group('decodeSampleSize', () {
    test('leaves less than twice to scale after the decode', () {
      // a 12 megapixel photo down to the chat size, an MMS step and the thumbnail
      expect(AttachmentPreparer.decodeSampleSize(from: 4624, to: 2048), 2);
      expect(AttachmentPreparer.decodeSampleSize(from: 4624, to: 640), 4);
      expect(AttachmentPreparer.decodeSampleSize(from: 4624, to: 320), 8);
      expect(AttachmentPreparer.decodeSampleSize(from: 8000, to: 2048), 2);
    });

    test('decodes whole a picture that is scaled under twice or not at all', () {
      expect(AttachmentPreparer.decodeSampleSize(from: 3088, to: 2048), 1);
      expect(AttachmentPreparer.decodeSampleSize(from: 2048, to: 2048), 1);
      expect(AttachmentPreparer.decodeSampleSize(from: 800, to: 2048), 1);
      expect(AttachmentPreparer.decodeSampleSize(from: 4096, to: 2048), 2);
      expect(AttachmentPreparer.decodeSampleSize(from: 4000, to: 0), 1);
    });
  });
}
