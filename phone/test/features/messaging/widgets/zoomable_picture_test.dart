import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/widgets/attachments/zoomable_picture.dart';

/// A picture that is in at once: a widget test cannot wait for a real decode.
class _ReadyImage extends ImageProvider<_ReadyImage> {
  _ReadyImage(this.image);

  final ui.Image image;

  @override
  Future<_ReadyImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_ReadyImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: image.clone())));
}

void main() {
  const page = Size(400, 600);

  group('PictureZoom', () {
    test('a picture lies fitted and centred in its page, the whole page while its size is unknown', () {
      expect(PictureZoom.pictureRect(page, const Size(4000, 3000)), const Rect.fromLTWH(0, 150, 400, 300));
      expect(PictureZoom.pictureRect(page, const Size(1000, 3000)), const Rect.fromLTWH(100, 0, 200, 600));
      expect(PictureZoom.pictureRect(page, null), Offset.zero & page);
    });

    test('scaling about a point keeps that point where it is', () {
      const focal = Offset(100, 200);
      final offset = PictureZoom.scaledAbout(offset: Offset.zero, from: 1, to: 2, focal: focal);
      expect(offset, const Offset(-100, -200));
      // The point of the picture under the focal point, before and after.
      expect((focal - offset) / 2, focal);

      final back = PictureZoom.scaledAbout(offset: offset, from: 2, to: 1, focal: focal);
      expect(back, Offset.zero);
    });

    test('the offset is held to the picture drawn, not to the page with its bars', () {
      const picture = Rect.fromLTWH(0, 150, 400, 300);

      // At 2x the picture is 800 by 600: across it pans from -400 to 0; down
      // it fills the page exactly, so it stays put.
      expect(
        PictureZoom.clampOffset(offset: const Offset(100, 100), scale: 2, page: page, picture: picture),
        const Offset(0, -300),
      );
      expect(
        PictureZoom.clampOffset(offset: const Offset(-900, -900), scale: 2, page: page, picture: picture),
        const Offset(-400, -300),
      );
      // At 3x it is 900 high: its top may not come below the page's top, nor
      // its bottom above the page's bottom.
      expect(
        PictureZoom.clampOffset(offset: const Offset(0, 0), scale: 3, page: page, picture: picture),
        const Offset(0, -450),
      );
      expect(
        PictureZoom.clampOffset(offset: const Offset(0, -2000), scale: 3, page: page, picture: picture),
        const Offset(0, -750),
      );
      // Under 1x it is centred both ways.
      expect(
        PictureZoom.clampOffset(offset: const Offset(50, 50), scale: 0.5, page: page, picture: picture),
        const Offset(100, 150),
      );
    });

    test('a double tap zooms in at the tapped point, and out when zoomed', () {
      const picture = Rect.fromLTWH(0, 150, 400, 300);

      final into = PictureZoom.doubleTapTarget(
        scale: 1,
        offset: Offset.zero,
        tap: const Offset(200, 300),
        page: page,
        picture: picture,
      );
      expect(into.scale, PictureZoom.doubleTapScale);
      expect(into.offset, const Offset(-300, -450));

      // At a corner the edges hold it: the corner stays in the page's corner.
      final corner = PictureZoom.doubleTapTarget(
        scale: 1,
        offset: Offset.zero,
        tap: const Offset(0, 150),
        page: page,
        picture: picture,
      );
      expect(corner.offset, const Offset(0, -375));

      final out = PictureZoom.doubleTapTarget(
        scale: 2.5,
        offset: into.offset,
        tap: const Offset(10, 10),
        page: page,
        picture: picture,
      );
      expect(out.scale, 1);
      expect(out.offset, Offset.zero);
    });

    test('a drag closes far enough down or flung down, never flung up', () {
      expect(PictureZoom.shouldDismiss(drag: const Offset(0, 100), velocity: Offset.zero, page: page), isTrue);
      expect(PictureZoom.shouldDismiss(drag: const Offset(0, 80), velocity: Offset.zero, page: page), isFalse);
      expect(PictureZoom.shouldDismiss(drag: const Offset(0, 20), velocity: const Offset(0, 900), page: page), isTrue);
      expect(
        PictureZoom.shouldDismiss(drag: const Offset(0, 200), velocity: const Offset(0, -900), page: page),
        isFalse,
      );
      expect(PictureZoom.shouldDismiss(drag: const Offset(0, -200), velocity: Offset.zero, page: page), isFalse);
    });

    test('the page clears as it is dragged, fully at half its height', () {
      expect(PictureZoom.dismissOpacity(Offset.zero, page), 1);
      expect(PictureZoom.dismissOpacity(const Offset(0, 150), page), 0.5);
      expect(PictureZoom.dismissOpacity(const Offset(0, -400), page), 0);
    });
  });

  group('ZoomablePicture', () {
    late ui.Image image;
    late List<Offset> dismissMoves;
    late List<Velocity> dismissEnds;
    late List<bool> zoomReports;

    setUp(() {
      dismissMoves = [];
      dismissEnds = [];
      zoomReports = [];
    });

    Future<void> pump(WidgetTester tester) async {
      image = (await tester.runAsync(() => createTestImage(width: 400, height: 300)))!;
      addTearDown(image.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: page,
              child: ZoomablePicture(
                image: _ReadyImage(image),
                active: true,
                onZoomChanged: zoomReports.add,
                onDismissUpdate: dismissMoves.add,
                onDismissEnd: dismissEnds.add,
              ),
            ),
          ),
        ),
      );
    }

    /// Where the page-sized box of the picture is drawn: its left top is the
    /// offset, its width over the page's is the scale.
    Rect shown(WidgetTester tester) => tester.getRect(find.byType(Image));

    double scaleOf(WidgetTester tester) => shown(tester).width / page.width;

    /// Two fingers from [fromSpan] apart to [toSpan] apart about the middle of
    /// the page; answers them still down unless [release].
    Future<List<TestGesture>> pinch(WidgetTester tester, double fromSpan, double toSpan, {bool release = true}) async {
      const centre = Offset(200, 300);
      final a = await tester.startGesture(centre - Offset(fromSpan / 2, 0), pointer: 1);
      final b = await tester.startGesture(centre + Offset(fromSpan / 2, 0), pointer: 2);
      await tester.pump();
      const steps = 10;
      final step = Offset((toSpan - fromSpan) / 2 / steps, 0);
      for (var i = 0; i < steps; i++) {
        await a.moveBy(-step);
        await b.moveBy(step);
        await tester.pump();
      }
      if (release) {
        await a.up();
        await b.up();
      }
      return [a, b];
    }

    Future<void> doubleTap(WidgetTester tester, Offset at) async {
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
    }

    testWidgets('a pinch zooms about the middle of the fingers and reports the zoom', (tester) async {
      await pump(tester);
      expect(shown(tester), Offset.zero & page);

      await pinch(tester, 100, 200);
      await tester.pumpAndSettle();

      expect(scaleOf(tester), closeTo(2, 0.01));
      // The point under the fingers stayed under them: the middle of the page.
      expect(shown(tester).topLeft.dx, closeTo(-200, 1));
      expect(shown(tester).topLeft.dy, closeTo(-300, 1));
      expect(zoomReports, [true]);
      expect(dismissMoves, isEmpty);
    });

    testWidgets('a pinch stops at the largest scale', (tester) async {
      await pump(tester);

      await pinch(tester, 50, 1000);
      await tester.pumpAndSettle();

      expect(scaleOf(tester), closeTo(PictureZoom.maxScale, 0.01));
    });

    testWidgets('a pinch under 1x follows the fingers and springs back to 1x on release', (tester) async {
      await pump(tester);

      final fingers = await pinch(tester, 200, 140, release: false);
      expect(scaleOf(tester), closeTo(0.7, 0.01));

      for (final finger in fingers) {
        await finger.up();
      }
      await tester.pumpAndSettle();

      expect(shown(tester), Offset.zero & page);
      expect(zoomReports, isEmpty);
    });

    testWidgets('a double tap zooms in at the tapped point and a second one zooms out', (tester) async {
      await pump(tester);

      await doubleTap(tester, const Offset(200, 300));

      expect(scaleOf(tester), closeTo(PictureZoom.doubleTapScale, 0.01));
      expect(shown(tester).topLeft, const Offset(-300, -450));

      await doubleTap(tester, const Offset(50, 50));

      expect(shown(tester), Offset.zero & page);
      expect(zoomReports, [true, false]);
    });

    testWidgets('zoomed, one finger pans, held at the edges of the picture and not of the page', (tester) async {
      await pump(tester);
      await doubleTap(tester, const Offset(200, 300));

      await tester.dragFrom(const Offset(200, 300), const Offset(1000, 1000));
      await tester.pumpAndSettle();

      // The picture's left and top edges came to the page's, no further: its
      // top is 150 * 2.5 below the box's top, so the box stands above.
      expect(shown(tester).topLeft, const Offset(0, -375));

      await tester.dragFrom(const Offset(200, 300), const Offset(-2000, -2000));
      await tester.pumpAndSettle();

      expect(shown(tester).topLeft, const Offset(-600, -525));
      expect(dismissMoves, isEmpty);
    });

    testWidgets('at 1x one finger does not move the picture: a drag goes to the drag to close', (tester) async {
      await pump(tester);

      await tester.timedDragFrom(const Offset(200, 300), const Offset(0, 150), const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(shown(tester), Offset.zero & page);
      final moved = dismissMoves.fold(Offset.zero, (sum, move) => sum + move);
      expect(moved.dy, greaterThan(100));
      expect(dismissEnds, hasLength(1));
      expect(dismissEnds.single.pixelsPerSecond.dy, greaterThan(0));
    });

    testWidgets('a page left behind goes back to 1x', (tester) async {
      await pump(tester);
      await doubleTap(tester, const Offset(200, 300));
      expect(scaleOf(tester), greaterThan(2));

      final picture = tester.widget<ZoomablePicture>(find.byType(ZoomablePicture));
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: page,
              child: ZoomablePicture(image: picture.image, active: false),
            ),
          ),
        ),
      );

      expect(shown(tester), Offset.zero & page);
    });
  });
}
