import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

import 'package:webtrit_phone/features/messaging/models/attachment_shares.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_preparer.dart';
import 'package:webtrit_phone/features/messaging/utils/video_compressor.dart';
import 'package:webtrit_phone/models/models.dart';

/// Thrown by [_FakeVideo.frame]: the run got past the conversions to the
/// thumbnail, which is where these tests stop it.
class _AtTheThumbnail implements Exception {}

/// A converter whose files come out of the sizes given, one per conversion,
/// and which remembers the bitrate each conversion was asked for.
class _FakeVideo implements VideoCompressor {
  _FakeVideo(this.sizes);

  final List<int> sizes;
  final aimedAt = <int>[];

  @override
  Future<VideoFacts> inspect(File source) async => const VideoFacts(width: 1280, height: 720, durationMs: 30000);

  @override
  Future<File> compress(
    File source,
    File target,
    VideoEncoding encoding, {
    void Function(double progress)? onProgress,
    Future<void>? cancel,
    bool fastStart = true,
    AudioEncoding? sound,
  }) async {
    aimedAt.add(encoding.videoBitrate);
    await target.writeAsBytes(List.filled(sizes[aimedAt.length - 1], 0));
    return target;
  }

  @override
  Future<File> frame(File source, Directory folder) async => throw _AtTheThumbnail();

  @override
  Future<File> frameFromLink(Uri link, Directory folder) async => throw const AttachmentNotPrepared('no_frame');
}

/// The picture plugin as a copier: what it is asked to make is the picture as
/// it came, so a GIF is read back as the same GIF.
class _CopyingImageCompress extends Fake implements FlutterImageCompressPlatform {
  final made = <String>[];

  @override
  Future<XFile?> compressAndGetFile(
    String path,
    String targetPath, {
    int minWidth = 1920,
    int minHeight = 1080,
    int inSampleSize = 1,
    int quality = 95,
    int rotate = 0,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
    int numberOfRetries = 5,
  }) async {
    made.add(targetPath.split('/').last);
    File(path).copySync(targetPath);
    return XFile(targetPath);
  }
}

/// A WebP that moves, made for these tests: 2 by 2 pixels, two frames, one
/// black and one white, a tenth of a second each (`img2webp -lossless`).
final _animatedWebp = base64Decode(
  'UklGRoQAAABXRUJQVlA4WAoAAAACAAAAAQAAAQAAQU5JTQYAAAD/////AABBTk1GJgAAAAAAAAAAAAEAAAEAAGQAAAJWUDhMDgAAAC8BQAAABxAR'
  '/Q9ERP8DQU5NRioAAAAAAAAAAAABAAABAABkAAAAVlA4TBEAAAAvAUAAAAfQ//73v/+BiOh/AAA=',
);

/// A WebP that does not: its first frame alone (`cwebp -lossless`).
final _stillWebp = base64Decode('UklGRhoAAABXRUJQVlA4TA4AAAAvAUAAAAcQEf0PRET/Aw==');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a file not prepared gives its row the failure of its reason, or that it was not prepared', () {
    expect(AttachmentNotPrepared.tooLarge.rowFailure, OutboxAttachment.tooLargeFailure);
    expect(AttachmentNotPrepared.notConverted.rowFailure, OutboxAttachment.notConvertedFailure);
    expect(const AttachmentNotPrepared('not_decoded').rowFailure, OutboxAttachment.notPreparedFailure);
  });

  group('the name a prepared file goes under', () {
    PreparedAttachment made({String? extension}) =>
        PreparedAttachment(file: File('prepared.m4a'), contentType: 'audio/mp4', extension: extension);

    test('takes the extension of what preparing made in place of its own', () {
      expect(made(extension: 'm4a').renamedFrom('song.mp3'), 'song.m4a');
      expect(made(extension: 'm4a').renamedFrom('live.set.flac'), 'live.set.m4a');
      expect(made(extension: 'm4a').renamedFrom('song'), 'song.m4a');
      expect(made(extension: 'm4a').renamedFrom('.mp3'), '.mp3.m4a');
    });

    test('is the picked one where preparing left the format as it was', () {
      expect(made().renamedFrom('song.mp3'), isNull);
      expect(made(extension: 'm4a').renamedFrom(null), isNull);
    });
  });

  group('the step of a ladder taken for a ceiling', () {
    test('is the first whose file is within it, each file made being measured', () async {
      final made = <int>[];
      final sizes = {2048: 447000, 1600: 205000, 1280: 114000, 1024: 72000, 800: 43000, 640: 27000};

      final step = await AttachmentPreparer.stepWithin<ImageEncoding>(100000, ImageShrinking.steps, (step) async {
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
        ImageShrinking.steps,
        (step) async => 27000,
      );

      expect(step, isNull);
    });

    test('begins where it is told to', () async {
      final made = <ImageEncoding>[];
      final first = ImageShrinking.firstTryFor(bytes: 100000, longestSide: 4032);

      await AttachmentPreparer.stepWithin<ImageEncoding>(100000, ImageShrinking.tries.skip(first), (step) async {
        made.add(step);
        return 90000;
      });

      expect(made, [const ImageEncoding(maxSide: 1600, quality: 60)]);
    });

    test('a photo a little over a step keeps its side at the quality below, not half its size', () async {
      // The photo of the run: 500021 bytes at 2048 and quality 80 against 498750.
      final sizes = {(2048, 80): 500021, (2048, 70): 370000, (1600, 70): 235490};
      final made = <ImageEncoding>[];

      final taken = await AttachmentPreparer.stepWithin<ImageEncoding>(498750, ImageShrinking.tries, (step) async {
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
      for (final step in ImageShrinking.tries) {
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

  group('what the head of a file says of transparency', () {
    List<int> png(int colourType) => [
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // the signature
      0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, // IHDR
      0, 0, 0, 1, 0, 0, 0, 1, 8, colourType, 0, 0, 0,
    ];
    List<int> webp(String chunk, {int flags = 0}) => [
      ...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits, ...chunk.codeUnits, 0, 0, 0, 0, flags, //
    ];

    test('a PNG may have it with an alpha channel or a palette, and has none in plain colours or greys', () {
      expect([
        for (final type in [3, 4, 6]) AttachmentPreparer.mayBeTransparent(png(type)),
      ], everyElement(isTrue));
      expect([
        for (final type in [0, 2]) AttachmentPreparer.mayBeTransparent(png(type)),
      ], everyElement(isFalse));
    });

    test('a GIF may have it, and a WebP where it is lossless or says it has alpha', () {
      expect(AttachmentPreparer.mayBeTransparent('GIF89a'.codeUnits), isTrue);
      expect(AttachmentPreparer.mayBeTransparent(webp('VP8L')), isTrue);
      expect(AttachmentPreparer.mayBeTransparent(webp('VP8X', flags: 0x10)), isTrue);
      expect(AttachmentPreparer.mayBeTransparent(webp('VP8X', flags: 0x02)), isFalse);
      expect(AttachmentPreparer.mayBeTransparent(webp('VP8 ')), isFalse);
    });

    test('a JPEG, anything else and a head cut short have none', () {
      expect(AttachmentPreparer.mayBeTransparent(const [0xFF, 0xD8, 0xFF, 0xE0]), isFalse);
      expect(AttachmentPreparer.mayBeTransparent(const []), isFalse);
      expect(AttachmentPreparer.mayBeTransparent(png(6).sublist(0, 20)), isFalse);
      expect(AttachmentPreparer.mayBeTransparent('RIFF'.codeUnits), isFalse);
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

  group('prepare', () {
    late Directory root;
    late Directory folder;

    setUp(() {
      root = Directory.systemTemp.createTempSync('attachment_preparer_test_');
      folder = Directory('${root.path}/f1');
    });
    tearDown(() => root.deleteSync(recursive: true));

    AttachmentTarget within(int? ceiling) =>
        AttachmentTarget(image: ImageEncoding.fallback, video: VideoEncoding.fallback, ceiling: ceiling);

    File source(String name, int bytes) => File('${root.path}/$name')..writeAsBytesSync(List.filled(bytes, 1));

    test(
      'a video still over its ceiling after three conversions, each aimed lower, fails and leaves no file',
      () async {
        const ceiling = 1000000;
        final video = _FakeVideo([1200000, 1100000, 1050000]);
        final preparer = AttachmentPreparer(video: video);

        await expectLater(
          preparer.prepare(AttachmentKind.video, source('clip.mp4', 10), folder, target: within(ceiling)),
          throwsA(AttachmentNotPrepared.tooLarge),
        );

        expect(video.aimedAt, hasLength(AttachmentPreparer.videoTries));
        expect(video.aimedAt, orderedEquals([...video.aimedAt]..sort((a, b) => b.compareTo(a))));
        expect(video.aimedAt.toSet(), hasLength(3));
        expect(File('${folder.path}/prepared.mp4').existsSync(), isFalse);
      },
    );

    test('a video over at the first conversion and exactly at its ceiling at the second is taken', () async {
      const ceiling = 1000000;
      final video = _FakeVideo([1200000, ceiling]);
      final preparer = AttachmentPreparer(video: video);

      // Taken: the run goes on from the file to its thumbnail.
      await expectLater(
        preparer.prepare(AttachmentKind.video, source('clip.mp4', 10), folder, target: within(ceiling)),
        throwsA(isA<_AtTheThumbnail>()),
      );

      expect(video.aimedAt, hasLength(2));
      expect(video.aimedAt.last, lessThan(video.aimedAt.first));
      expect(File('${folder.path}/prepared.mp4').lengthSync(), ceiling);
    });

    test('a file sent as it is goes at exactly its ceiling and fails one byte over; a voice message too', () async {
      const preparer = AttachmentPreparer();

      for (final kind in [AttachmentKind.document, AttachmentKind.voice]) {
        final at = source('at_${kind.name}', 500);
        final prepared = await preparer.prepare(kind, at, folder, target: within(500), contentType: 'x/y');
        expect(prepared.file.path, at.path, reason: kind.name);
        expect(prepared.contentType, 'x/y');

        await expectLater(
          preparer.prepare(kind, source('over_${kind.name}', 501), folder, target: within(500)),
          throwsA(AttachmentNotPrepared.tooLarge),
          reason: kind.name,
        );
      }
      // Measured only: nothing was made of either.
      expect(folder.existsSync(), isFalse);
    });

    test('a GIF over its ceiling fails for its size and is not made smaller', () async {
      final plugin = FlutterImageCompressPlatform.instance;
      final copier = _CopyingImageCompress();
      FlutterImageCompressPlatform.instance = copier;
      addTearDown(() => FlutterImageCompressPlatform.instance = plugin);
      // A picture of one pixel, 43 bytes.
      final gif = File('${root.path}/a.gif')
        ..writeAsBytesSync([
          ...'GIF89a'.codeUnits,
          1, 0, 1, 0, 0x80, 0, 0, 0, 0, 0, 0xff, 0xff, 0xff, 0x21, 0xf9, 4, 1, 0, 0, 0, 0, //
          0x2c, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 1, 0, 0x3b,
        ]);

      await expectLater(
        const AttachmentPreparer().prepare(AttachmentKind.image, gif, folder, target: within(42)),
        throwsA(AttachmentNotPrepared.tooLarge),
      );

      // Only the probe that tells its orientation was made, and let go.
      expect(copier.made, ['probe.jpg']);
      expect(folder.listSync(), isEmpty);
    });

    test('a WebP that moves goes as it came where the message has no size, and as a JPEG where it has', () async {
      final plugin = FlutterImageCompressPlatform.instance;
      final copier = _CopyingImageCompress();
      FlutterImageCompressPlatform.instance = copier;
      addTearDown(() => FlutterImageCompressPlatform.instance = plugin);
      // Named as a keyboard of GIFs names it: the name is not what it is told by.
      final webp = File('${root.path}/party.gif')..writeAsBytesSync(_animatedWebp);

      final inChat = await const AttachmentPreparer().prepare(AttachmentKind.image, webp, folder, target: within(null));

      expect(inChat.file.path, webp.path);
      expect(inChat.contentType, 'image/webp');
      expect((inChat.width, inChat.height), (2, 2));
      // The thumbnail is made as of any picture, and nothing else is.
      expect(copier.made, ['probe.jpg', 'thumbnail.jpg']);
      expect(inChat.thumbnail?.path, '${folder.path}/thumbnail.jpg');

      // A message a mobile operator carries: it is not known to take a WebP,
      // so the picture arrives still rather than not at all.
      copier.made.clear();
      final sized = await const AttachmentPreparer().prepare(
        AttachmentKind.image,
        webp,
        folder,
        target: within(500000),
      );

      expect(sized.file.path, '${folder.path}/prepared.jpg');
      expect(sized.contentType, 'image/jpeg');
      expect(copier.made, contains('prepared.jpg'));
    });

    /// A logo: a red square on a ground that is not there.
    List<int> transparentPng() {
      final logo = img.Image(width: 40, height: 30, numChannels: 4);
      img.fillRect(logo, x1: 15, y1: 10, x2: 25, y2: 20, color: img.ColorRgba8(255, 0, 0, 255));
      return img.encodePng(logo);
    }

    String rgb(img.Image image, int x, int y) {
      final pixel = image.getPixel(x, y);
      return '${pixel.r.toInt()},${pixel.g.toInt()},${pixel.b.toInt()}';
    }

    test('a picture with transparent pixels is made of a copy with white under them, the thumbnail too', () async {
      final plugin = FlutterImageCompressPlatform.instance;
      // The copier writes what it was handed: read back, it shows what a
      // platform's JPEG writer would have been given.
      final copier = _CopyingImageCompress();
      FlutterImageCompressPlatform.instance = copier;
      addTearDown(() => FlutterImageCompressPlatform.instance = plugin);
      final logo = File('${root.path}/logo.png')..writeAsBytesSync(transparentPng());

      final prepared = await const AttachmentPreparer().prepare(
        AttachmentKind.image,
        logo,
        folder,
        target: within(null),
      );

      for (final made in [prepared.file, prepared.thumbnail!]) {
        final handed = img.decodeImage(made.readAsBytesSync())!;
        expect((handed.width, handed.height), (40, 30), reason: made.path);
        expect(rgb(handed, 1, 1), '255,255,255', reason: made.path);
        expect(rgb(handed, 20, 15), '255,0,0', reason: made.path);
      }
      // The copy is the preparer's own work file, and goes when it is done.
      expect(File('${folder.path}/opaque.png').existsSync(), isFalse);
      // The picked file is left as it was.
      expect(img.decodePng(logo.readAsBytesSync())!.getPixel(1, 1).a.toInt(), 0);
    });

    test('a picture with nothing transparent is handed over as it came, with no copy made', () async {
      final plugin = FlutterImageCompressPlatform.instance;
      final copier = _CopyingImageCompress();
      FlutterImageCompressPlatform.instance = copier;
      addTearDown(() => FlutterImageCompressPlatform.instance = plugin);
      final solid = img.Image(width: 40, height: 30, numChannels: 3);
      img.fill(solid, color: img.ColorRgb8(0, 0, 255));
      final bytes = img.encodePng(solid);
      final photo = File('${root.path}/solid.png')..writeAsBytesSync(bytes);

      final prepared = await const AttachmentPreparer().prepare(
        AttachmentKind.image,
        photo,
        folder,
        target: within(null),
      );

      expect(prepared.file.readAsBytesSync(), bytes);
    });

    test('the thumbnail made of a received picture has white under what was transparent', () async {
      final plugin = FlutterImageCompressPlatform.instance;
      FlutterImageCompressPlatform.instance = _CopyingImageCompress();
      addTearDown(() => FlutterImageCompressPlatform.instance = plugin);
      final logo = File('${root.path}/logo.png')..writeAsBytesSync(transparentPng());
      final target = File('${root.path}/cache/a.thumb');
      target.parent.createSync(recursive: true);

      final thumbnail = await const AttachmentPreparer().thumbnailOfPicture(logo, target);

      expect(rgb(img.decodeImage(thumbnail!.readAsBytesSync())!, 1, 1), '255,255,255');
      expect(target.parent.listSync().map((entry) => entry.path.split('/').last), ['a.thumb']);
    });

    test('a WebP that does not move is made a JPEG as any picture is', () async {
      final plugin = FlutterImageCompressPlatform.instance;
      final copier = _CopyingImageCompress();
      FlutterImageCompressPlatform.instance = copier;
      addTearDown(() => FlutterImageCompressPlatform.instance = plugin);
      final webp = File('${root.path}/still.webp')..writeAsBytesSync(_stillWebp);

      final prepared = await const AttachmentPreparer().prepare(
        AttachmentKind.image,
        webp,
        folder,
        target: within(null),
      );

      expect(prepared.file.path, '${folder.path}/prepared.jpg');
      expect(prepared.contentType, 'image/jpeg');
      expect(copier.made, ['probe.jpg', 'prepared.jpg', 'thumbnail.jpg']);
    });

    test('what is read of a picture at the pick says whether it moves, by its bytes', () async {
      const preparer = AttachmentPreparer();
      final moving = File('${root.path}/a.jpg')..writeAsBytesSync(_animatedWebp);
      final still = File('${root.path}/b.gif')..writeAsBytesSync(_stillWebp);

      expect((await preparer.inspect(AttachmentKind.image, moving)).contentType, 'image/webp');
      expect((await preparer.inspect(AttachmentKind.image, still)).contentType, isNull);
    });
  });
}
