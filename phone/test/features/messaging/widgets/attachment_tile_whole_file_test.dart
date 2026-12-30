import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_tile.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// A cache that tells of a file come onto the device when the test says so.
class _Cache extends AttachmentsRepository {
  _Cache(String root) : super.withLinks(root, (ids) async => {});

  final _arrived = StreamController<String>.broadcast();

  @override
  Stream<String> get fetched => _arrived.stream;

  void keepThumbnail(String id, List<int> bytes) => File('$root/$id.thumb')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);

  void keepFile(String id, List<int> bytes) => File('$root/$id')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);

  /// The file of [id] comes onto the device, fetched ahead.
  void arrive(String id, List<int> bytes) {
    keepFile(id, bytes);
    _arrived.add(id);
  }
}

/// An animation of two frames of one pixel, a tenth of a second each, played
/// without an end.
const _gif = <int>[
  ...[0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80, 0x00, 0x00],
  ...[0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF],
  ...[0x21, 0xFF, 0x0B, 0x4E, 0x45, 0x54, 0x53, 0x43, 0x41, 0x50, 0x45, 0x32, 0x2E, 0x30, 0x03, 0x01, 0x00, 0x00, 0x00],
  ...[0x21, 0xF9, 0x04, 0x00, 0x0A, 0x00, 0x00, 0x00],
  ...[0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x02, 0x02, 0x44, 0x01, 0x00],
  ...[0x21, 0xF9, 0x04, 0x00, 0x0A, 0x00, 0x00, 0x00],
  ...[0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x02, 0x02, 0x4C, 0x01, 0x00],
  0x3B,
];

/// A WebP that moves, made for these tests: 2 by 2 pixels, two frames, one
/// black and one white, a tenth of a second each (`img2webp -lossless`).
final _webp = base64Decode(
  'UklGRoQAAABXRUJQVlA4WAoAAAACAAAAAQAAAQAAQU5JTQYAAAD/////AABBTk1GJgAAAAAAAAAAAAEAAAEAAGQAAAJWUDhMDgAAAC8BQAAABxAR'
  '/Q9ERP8DQU5NRioAAAAAAAAAAAABAAABAABkAAAAVlA4TBEAAAAvAUAAAAfQ//73v/+BiOh/AAA=',
);

void main() {
  late Directory root;
  late _Cache cache;

  /// A picture as a phone sends it, far larger than any tile, and its
  /// thumbnail, at the size the attachment below says.
  late List<int> photo;
  late List<int> thumbnail;

  Future<List<int>> png(int width, int height) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
        .drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..color = const Color(0xFF336699));
    final image = await recorder.endRecording().toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  setUpAll(() async {
    photo = await png(1600, 800);
    thumbnail = await png(320, 160);

    // The animations the tests below go by are ones the platform reads as such.
    for (final animation in [Uint8List.fromList(_gif), _webp]) {
      final codec = await ui.instantiateImageCodec(animation);
      expect(codec.frameCount, 2);
      codec.dispose();
    }
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachment_tile_whole_file_test_');
    cache = _Cache(root.path);
  });

  tearDown(() {
    cache.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
    // A decoded picture of one test is not found decoded by the next.
    imageCache.clear();
  });

  MessageAttachment picture(
    String id, {
    String kind = 'image',
    String contentType = 'image/jpeg',
    String? fileName,
    int width = 1600,
  }) => MessageAttachment(
    id: id,
    position: 0,
    kindName: kind,
    statusName: 'ready',
    contentType: contentType,
    fileName: fileName,
    width: width,
    height: 800,
    thumbnailContentType: 'image/jpeg',
    thumbnailWidth: 320,
    thumbnailHeight: 160,
  );

  /// The tile at [size], on the screen of a test: 3 pixels to a point.
  Widget wrap(MessageAttachment attachment, Size size, {bool disableAnimations = false, bool drawsFile = true}) =>
      RepositoryProvider<AttachmentsRepository>.value(
        value: cache,
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
                child: Center(
                  child: SizedBox.fromSize(
                    size: size,
                    child: AttachmentTile(attachment: attachment, onOpen: (_) {}, drawsFile: drawsFile),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  /// The tile of a picture alone in its message, and a tile of an album of
  /// several.
  const lone = Size(200, 100);
  const small = Size(128, 128);

  MessageAttachment gif(String id) => picture(id, contentType: 'image/gif');

  final gifMark = find.text('GIF');

  /// The file a picture on screen is decoded from, bounded in size: both the
  /// thumbnail and the file itself are; null for any other picture.
  File? sourceOf(Widget widget) {
    if (widget is! Image) return null;
    final image = widget.image;
    final inner = image is ResizeImage ? image.imageProvider : null;
    return inner is FileImage ? inner.file : null;
  }

  bool isThumbnail(File? file) => file != null && file.path.endsWith('.thumb');

  final ofFile = find.byWidgetPredicate((widget) => sourceOf(widget) != null && !isThumbnail(sourceOf(widget)));
  final ofThumbnail = find.byWidgetPredicate((widget) => isThumbnail(sourceOf(widget)));

  /// Lets the picture found by [finder] be read and decoded, a bounded
  /// while: it is real work, which fake time does not move, and its steps
  /// go on only as the test pumps. Answers the picture decoded, or null
  /// where it could not be.
  Future<ui.Image?> decoded(WidgetTester tester, Finder finder) async {
    ui.Image? image;
    var done = false;
    final listener = ImageStreamListener((info, _) {
      image = info.image;
      done = true;
    }, onError: (_, _) => done = true);
    final stream = tester.widget<Image>(finder).image.resolve(ImageConfiguration.empty)..addListener(listener);
    for (var i = 0; i < 100 && !done; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    stream.removeListener(listener);
    // The picture comes in over the thumbnail.
    await tester.pumpAndSettle();
    return image;
  }

  /// What is drawn of the file, once its first frame is in.
  final drawnOfFile = find.descendant(of: ofFile, matching: find.byKey(const ValueKey('file')));

  /// How many times the picture drawn of the file changes while two
  /// seconds pass: an animation that plays shows frame after frame.
  Future<int> framesChanged(WidgetTester tester) async {
    final raw = find.descendant(of: drawnOfFile, matching: find.byType(RawImage));
    var last = tester.widget<RawImage>(raw).image!.clone();
    var changes = 0;
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
      final now = tester.widget<RawImage>(raw).image!;
      if (!now.isCloneOf(last)) {
        changes++;
        last.dispose();
        last = now.clone();
      }
    }
    last.dispose();
    return changes;
  }

  testWidgets('a tile much larger than its thumbnail draws the file that is here, decoded at the size of the tile', (
    tester,
  ) async {
    cache
      ..keepThumbnail('p', thumbnail)
      ..keepFile('p', photo);

    await tester.pumpWidget(wrap(picture('p'), lone));

    // The thumbnail is all that shows until the first frame of the file is
    // decoded.
    expect(ofFile, findsOneWidget);
    expect(find.descendant(of: ofFile, matching: ofThumbnail), findsOneWidget);
    expect(drawnOfFile, findsNothing);

    final resized = tester.widget<Image>(ofFile).image as ResizeImage;
    expect((resized.imageProvider as FileImage).file.path, '${root.path}/p');

    final image = await decoded(tester, ofFile);

    // 200 points of 3 pixels, not the 1600 of the file.
    expect(math.max(image!.width, image.height), 600);
    // The file is drawn, and the thumbnail is gone from under it.
    expect(find.descendant(of: drawnOfFile, matching: find.byType(RawImage)), findsOneWidget);
    expect(ofThumbnail, findsNothing);
    // A picture that does not move has no mark and plays nothing.
    expect(gifMark, findsNothing);
    expect(await framesChanged(tester), 0);
  });

  testWidgets('the thumbnail stays whole under the file while the file comes in', (tester) async {
    cache
      ..keepThumbnail('p', thumbnail)
      ..keepFile('p', photo);

    await tester.pumpWidget(wrap(picture('p'), lone));
    final listener = ImageStreamListener((_, _) {});
    final stream = tester.widget<Image>(ofFile).image.resolve(ImageConfiguration.empty)..addListener(listener);
    for (var i = 0; i < 100 && drawnOfFile.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    stream.removeListener(listener);
    await tester.pump(const Duration(milliseconds: 50));

    // Half way in: the file is not whole yet, and the thumbnail is not faded.
    expect(drawnOfFile, findsOneWidget);
    expect(ofThumbnail, findsOneWidget);
    final fades = find.descendant(of: ofFile, matching: find.byType(FadeTransition));
    expect(find.descendant(of: fades, matching: ofThumbnail), findsNothing);
    final fade = tester.widget<FadeTransition>(find.ancestor(of: find.byKey(const ValueKey('file')), matching: fades));
    expect(fade.opacity.value, inExclusiveRange(0, 1));

    await tester.pumpAndSettle();

    expect(ofThumbnail, findsNothing);
  });

  testWidgets('a tile cut from a picture of other proportions decodes enough to cover it, and no more than twice it', (
    tester,
  ) async {
    cache
      ..keepThumbnail('p', thumbnail)
      ..keepFile('p', photo);

    // 200 by 150 points cut from a picture twice as wide as tall: 300 points of it cover the tile.
    await tester.pumpWidget(wrap(picture('p'), const Size(200, 150)));

    expect((tester.widget<Image>(ofFile).image as ResizeImage).width, 900);

    // A square cut from a panorama four times as wide as tall would take 800
    // points of it; twice the tile is what it gets.
    await tester.pumpWidget(wrap(picture('p', width: 3200), const Size(200, 200)));

    expect((tester.widget<Image>(ofFile).image as ResizeImage).width, 1200);
  });

  testWidgets('a thumbnail is decoded within a bound, whatever size its sender gave it', (tester) async {
    cache.keepThumbnail('p', thumbnail);

    await tester.pumpWidget(wrap(picture('p'), small));

    final image = tester.widget<Image>(ofThumbnail).image as ResizeImage;
    expect((image.width, image.height, image.policy, image.allowUpscaling), (1024, 1024, ResizeImagePolicy.fit, false));
  });

  testWidgets('a tile near the size of its thumbnail keeps the thumbnail, though the file is here', (tester) async {
    cache
      ..keepThumbnail('p', thumbnail)
      ..keepFile('p', photo);

    await tester.pumpWidget(wrap(picture('p'), small));

    expect(ofThumbnail, findsOneWidget);
    expect(ofFile, findsNothing);
  });

  testWidgets('a large tile keeps the thumbnail while the file is not here, and draws the file when it comes', (
    tester,
  ) async {
    cache.keepThumbnail('p', thumbnail);

    await tester.pumpWidget(wrap(picture('p'), lone));

    expect(ofThumbnail, findsOneWidget);
    expect(ofFile, findsNothing);

    // The file of another attachment changes nothing.
    await tester.runAsync(() async => cache.arrive('other', photo));
    await tester.pump();

    expect(ofFile, findsNothing);

    await decoded(tester, ofThumbnail);
    await tester.runAsync(() async => cache.arrive('p', photo));
    await tester.pump();

    expect(ofFile, findsOneWidget);
    // The thumbnail is drawn in the very frame the file is found in: the
    // tile is not empty between the two.
    expect(tester.widget<RawImage>(find.descendant(of: ofThumbnail, matching: find.byType(RawImage))).image, isNotNull);

    await decoded(tester, ofFile);

    expect(drawnOfFile, findsOneWidget);
    expect(ofThumbnail, findsNothing);
  });

  testWidgets('a file the platform cannot read leaves the thumbnail in its place', (tester) async {
    cache
      ..keepThumbnail('p', thumbnail)
      ..keepFile('p', const [1, 2, 3]);

    await tester.pumpWidget(wrap(picture('p'), lone));

    expect(await decoded(tester, ofFile), isNull);

    expect(tester.takeException(), isNull);
    // Nothing is drawn of the file, and the thumbnail is.
    expect(drawnOfFile, findsNothing);
    expect(find.descendant(of: ofThumbnail, matching: find.byType(RawImage)), findsOneWidget);
  });

  testWidgets('a video stays on its thumbnail at any size, and so does a picture where the tile is told to', (
    tester,
  ) async {
    for (final (attachment, drawsFile) in [
      (picture('v', kind: 'video', contentType: 'video/mp4'), true),
      // The grid of a conversation's media: thumbnails only, with no mark.
      (picture('p'), false),
      (gif('g'), false),
    ]) {
      cache
        ..keepThumbnail(attachment.id, thumbnail)
        ..keepFile(attachment.id, attachment.id == 'g' ? _gif : photo);

      await tester.pumpWidget(wrap(attachment, lone, drawsFile: drawsFile));

      expect(ofThumbnail, findsOneWidget, reason: attachment.id);
      expect(ofFile, findsNothing, reason: attachment.id);
      expect(gifMark, findsNothing, reason: attachment.id);
    }
  });

  group('an animation', () {
    testWidgets('whose file is not here is its thumbnail with a mark, at any size, under a name of its own', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      cache.keepThumbnail('g', thumbnail);

      for (final size in [lone, small]) {
        await tester.pumpWidget(wrap(gif('g'), size));

        expect(ofThumbnail, findsOneWidget, reason: '$size');
        expect(ofFile, findsNothing, reason: '$size');
        expect(gifMark, findsOneWidget, reason: '$size');
        // The name says what it is; the mark is not read a second time.
        expect(
          tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentTileId)),
          isSemantics(label: 'GIF', identifier: messageAttachmentTileId, isButton: true, hasTapAction: true),
          reason: '$size',
        );
      }

      handle.dispose();
    });

    testWidgets('whose file is here plays in a tile of an album too, decoded at its size, and has no mark', (
      tester,
    ) async {
      cache
        ..keepThumbnail('g', thumbnail)
        ..keepFile('g', _gif);

      await tester.pumpWidget(wrap(gif('g'), small));

      // The mark is there until the file is drawn.
      expect(gifMark, findsOneWidget);
      // 128 points of a picture twice as wide as tall: 256 of it cover the tile.
      expect((tester.widget<Image>(ofFile).image as ResizeImage).width, 768);

      await decoded(tester, ofFile);

      expect(drawnOfFile, findsOneWidget);
      expect(ofThumbnail, findsNothing);
      expect(gifMark, findsNothing);
      expect(await framesChanged(tester), greaterThan(1));
    });

    testWidgets('whose file comes while its tile is on screen starts to play', (tester) async {
      cache.keepThumbnail('g', thumbnail);

      await tester.pumpWidget(wrap(gif('g'), small));

      expect(ofFile, findsNothing);
      expect(gifMark, findsOneWidget);

      await tester.runAsync(() async => cache.arrive('g', _gif));
      await tester.pump();
      await decoded(tester, ofFile);

      expect(gifMark, findsNothing);
      expect(await framesChanged(tester), greaterThan(1));
    });

    testWidgets('that is a WebP plays the same from its file, and has no mark before: its type does not tell', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final webp = picture('w', contentType: 'image/webp');
      cache.keepThumbnail('w', thumbnail);

      await tester.pumpWidget(wrap(webp, small));

      expect(ofThumbnail, findsOneWidget);
      expect(ofFile, findsNothing);
      expect(gifMark, findsNothing);
      // Named as any picture: it may as well be a still one.
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentTileId)),
        isSemantics(label: 'Photo', identifier: messageAttachmentTileId, isButton: true, hasTapAction: true),
      );

      await tester.runAsync(() async => cache.arrive('w', _webp));
      await tester.pump();
      await decoded(tester, ofFile);

      expect(drawnOfFile, findsOneWidget);
      expect(ofThumbnail, findsNothing);
      expect(gifMark, findsNothing);
      expect(await framesChanged(tester), greaterThan(1));

      handle.dispose();
    });

    testWidgets('that is a WebP stays still where the system asks for no animations, as any picture of its size', (
      tester,
    ) async {
      final webp = picture('w', contentType: 'image/webp');
      cache
        ..keepThumbnail('w', thumbnail)
        ..keepFile('w', _webp);

      await tester.pumpWidget(wrap(webp, small, disableAnimations: true));

      expect(ofThumbnail, findsOneWidget);
      expect(ofFile, findsNothing);

      await tester.pumpWidget(wrap(webp, lone, disableAnimations: true));
      await decoded(tester, ofFile);

      expect(drawnOfFile, findsOneWidget);
      expect(gifMark, findsNothing);
      expect(await framesChanged(tester), 0);
    });

    testWidgets('stays still, with its mark, where the system asks for no animations', (tester) async {
      cache
        ..keepThumbnail('g', thumbnail)
        ..keepFile('g', _gif);

      // A tile near the size of the thumbnail keeps the thumbnail.
      await tester.pumpWidget(wrap(gif('g'), small, disableAnimations: true));

      expect(ofThumbnail, findsOneWidget);
      expect(ofFile, findsNothing);
      expect(gifMark, findsOneWidget);

      // A large one draws the file as it does of any picture: its first
      // frame, which does not move, under the mark.
      await tester.pumpWidget(wrap(gif('g'), lone, disableAnimations: true));
      await decoded(tester, ofFile);

      expect(drawnOfFile, findsOneWidget);
      expect(gifMark, findsOneWidget);
      expect(await framesChanged(tester), 0);
    });
  });
}
