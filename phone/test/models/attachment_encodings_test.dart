import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  group('the limits for a sender', () {
    const limits = AttachmentsInfo(
      kinds: ['image'],
      maxCount: 10,
      maxMessageSize: 950000,
      tollFreeMaxMessageSize: 498750,
    );

    test('a toll-free number has the size the core sets for it, any other the ordinary one', () {
      expect(limits.forSender('+18005550101').maxMessageSize, 498750);
      expect(limits.forSender('18005550101').maxMessageSize, 498750);
      expect(limits.forSender('+12025550101').maxMessageSize, 950000);
      // A sender not known, or no number at all, is not taken for a toll-free one.
      expect(limits.forSender(null).maxMessageSize, 950000);
      expect(limits.forSender('1124').maxMessageSize, 950000);
    });

    test('nothing else of the limits changes with the sender', () {
      final tollFree = limits.forSender('+18005550101');
      expect((tollFree.kinds, tollFree.maxCount), (limits.kinds, limits.maxCount));
    });

    test('where the core sets one size for every sender the limits are as they came', () {
      const one = AttachmentsInfo(maxMessageSize: 950000);
      expect(identical(one.forSender('+18005550101'), one), isTrue);
    });
  });

  group('the steps of a picture for a message with a size', () {
    test('fall by the side and the quality together, to the least a photo is sent at', () {
      expect(ImageEncoding.steps.first, ImageEncoding.fallback);
      expect(ImageEncoding.steps.last, const ImageEncoding(maxSide: 640, quality: 40));
      for (var i = 1; i < ImageEncoding.steps.length; i++) {
        expect(ImageEncoding.steps[i].maxSide, lessThan(ImageEncoding.steps[i - 1].maxSide));
        expect(ImageEncoding.steps[i].quality, lessThanOrEqualTo(ImageEncoding.steps[i - 1].quality));
      }
    });

    test('between two steps the upper side is tried at the lower quality before the side is given up', () {
      expect(
        [for (final encoding in ImageEncoding.tries) (encoding.maxSide, encoding.quality)],
        [
          (2048, 80),
          (2048, 70),
          (1600, 70),
          (1600, 60),
          (1280, 60),
          // 1280 and 1024 are at one quality: nothing lies between them.
          (1024, 60),
          (1024, 50),
          (800, 50),
          (800, 40),
          (640, 40),
        ],
      );
      // Every step is a try, in its order, and the floor is the last of both.
      expect(ImageEncoding.tries.where(ImageEncoding.steps.contains).toList(), ImageEncoding.steps);
      expect(ImageEncoding.tries.last, ImageEncoding.steps.last);
    });

    test('begin for a photo at the first try that could fit the bytes it may take', () {
      ImageEncoding first(int bytes, {int longestSide = 4032}) {
        return ImageEncoding.tries[ImageEncoding.firstTryFor(bytes: bytes, longestSide: longestSide)];
      }

      // The whole of a message: the full size is worth a try.
      expect(first(480000), const ImageEncoding(maxSide: 2048, quality: 80));
      // A photo that was a little over at the full size has the same side to fall to.
      expect(first(250000), const ImageEncoding(maxSide: 2048, quality: 70));
      // A fifth of a message: not before 1600 at the lower quality.
      expect(first(100000), const ImageEncoding(maxSide: 1600, quality: 60));
      // A tenth: from 1024 down.
      expect(first(45000), const ImageEncoding(maxSide: 1024, quality: 60));
      expect(first(20000), const ImageEncoding(maxSide: 800, quality: 50));
      // Less than any try makes: the last is made, and measured.
      expect(first(1000), const ImageEncoding(maxSide: 640, quality: 40));
    });

    test('begin higher for a picture that is small already: it is not enlarged', () {
      // 800 pixels at the quality of the first step is a file of the fifth's size.
      expect(ImageEncoding.firstTryFor(bytes: 100000, longestSide: 800), 0);
      // (About 89000 at 1600 and quality 60 is 22000 for a picture of 800, a quarter of it.)
      expect(
        ImageEncoding.tries[ImageEncoding.firstTryFor(bytes: 30000, longestSide: 800)],
        const ImageEncoding(maxSide: 1600, quality: 60),
      );
    });
  });

  group('a video made to fit a size', () {
    test('has its bitrates counted from the size and its length, and a frame its picture can fill', () {
      // Ten seconds in 480 KB: 384 kbit/s in all.
      final ten = VideoEncoding.fitting(bytes: 480000, durationMs: 10000)!;
      expect(ten.audioBitrate, 32000);
      expect(ten.videoBitrate, inInclusiveRange(300000, 346000));
      expect(ten.maxSide, 480);

      // Thirty seconds: 128 kbit/s in all, the smallest frame and sound.
      final thirty = VideoEncoding.fitting(bytes: 480000, durationMs: 30000)!;
      expect(thirty.audioBitrate, 16000);
      expect(thirty.maxSide, 320);
      expect(thirty.videoBitrate, lessThan(110000));

      // Two seconds: as a chat's video at the most.
      final two = VideoEncoding.fitting(bytes: 480000, durationMs: 2000)!;
      expect(two.maxSide, 1280);
      expect(two.videoBitrate, lessThanOrEqualTo(VideoEncoding.fallback.videoBitrate));
    });

    test('what it asks for is within the size', () {
      for (final durationMs in [3000, 10000, 20000, 37000]) {
        final encoding = VideoEncoding.fitting(bytes: 480000, durationMs: durationMs)!;
        final asked = (encoding.videoBitrate + encoding.audioBitrate) * durationMs ~/ 8000;
        expect(asked, lessThan(480000), reason: '$durationMs ms');
      }
    });

    test('is none when it would not fit at the least', () {
      expect(VideoEncoding.leastBytes(60000), 765000);
      expect(VideoEncoding.fitting(bytes: 480000, durationMs: 60000), isNull);
      expect(VideoEncoding.fitting(bytes: 765000, durationMs: 60000), isNotNull);
      expect(VideoEncoding.fitting(bytes: 480000, durationMs: 0), isNull);
    });
  });

  group('a sound made to fit a size', () {
    test('begins as a voice message is recorded and goes down to the sound of a call', () {
      expect(AudioEncoding.steps.first, const AudioEncoding(bitrate: 32000, sampleRate: 22050));
      expect(AudioEncoding.steps.last, const AudioEncoding(bitrate: 16000, sampleRate: 16000));
    });

    test('takes the first step at which it fits', () {
      // A minute: 251 KB at the first step.
      expect(AudioEncoding.fitting(bytes: 480000, durationMs: 60000), AudioEncoding.steps[0]);
      expect(AudioEncoding.fitting(bytes: 200000, durationMs: 60000), AudioEncoding.steps[1]);
      // Three minutes: only the last.
      expect(AudioEncoding.fitting(bytes: 480000, durationMs: 180000), AudioEncoding.steps[2]);
      expect(AudioEncoding.fitting(bytes: 480000, durationMs: 240000), isNull);
    });

    test('of a video is the step its whole bitrate leaves room for', () {
      expect(AudioEncoding.forVideo(400000), AudioEncoding.steps[0]);
      expect(AudioEncoding.forVideo(200000), AudioEncoding.steps[1]);
      expect(AudioEncoding.forVideo(110000), AudioEncoding.steps[2]);
      expect(AudioEncoding.ofBitrate(24000), AudioEncoding.steps[1]);
      expect(AudioEncoding.ofBitrate(128000), AudioEncoding.steps[0]);
      expect(AudioEncoding.ofBitrate(8000), AudioEncoding.steps[2]);
    });
  });
}
