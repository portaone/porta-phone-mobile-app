import 'dart:io';

import 'package:flutter/gestures.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/zoomable_picture.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../attachments_fixtures.dart';

class _MockActions extends Mock implements AttachmentActions {}

/// A video that is ready at once and draws a black frame.
class _FakePlayer extends AttachmentMediaPlayer {
  @override
  bool isReady = false;

  @override
  bool isPlaying = false;

  @override
  bool get isBuffering => false;

  @override
  bool get isEnded => false;

  @override
  Duration get position => Duration.zero;

  @override
  Duration? get duration => const Duration(seconds: 10);

  @override
  double? get aspectRatio => 16 / 9;

  @override
  bool get hasPicture => true;

  @override
  Object? get error => null;

  @override
  Future<void> open({bool autoPlay = true}) async {
    isReady = true;
    isPlaying = autoPlay;
    notifyListeners();
  }

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Widget buildView(BuildContext context) => const ColoredBox(color: Color(0xFF000000));
}

void main() {
  late Directory root;
  late AttachmentsRepository cache;

  // The test surface: 800 by 600.
  const centre = Offset(400, 300);

  setUp(() {
    root = Directory.systemTemp.createTempSync('attachment_viewer_gestures_test_');
    cache = attachmentsRepositoryAt('${root.path}/cache');
  });

  tearDown(() {
    cache.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// A picture whose file is on the device. The bytes are no picture: a
  /// widget test never decodes a file, so the picture is taken as filling its
  /// page, which is all the gestures need.
  MessageAttachment picture(String id) {
    File('${root.path}/cache/$id')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1]);
    return MessageAttachment(id: id, position: 0, kindName: 'image', statusName: 'ready');
  }

  const video = MessageAttachment(id: 'v', position: 0, kindName: 'video', statusName: 'ready');

  Future<void> open(WidgetTester tester, List<MessageAttachment> attachments, MessageAttachment opened) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AttachmentsRepository>.value(value: cache),
          RepositoryProvider<AttachmentActions>.value(value: _MockActions()),
        ],
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => AttachmentViewer.show(context, attachments, opened, playerOf: (_, _) => _FakePlayer()),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder viewer() => find.bySemanticsIdentifier(attachmentViewerId);

  /// The scale of the picture in sight: its page-sized box over the page.
  double scaleOf(WidgetTester tester) => tester.getRect(find.byType(Image)).width / 800;

  Future<void> doubleTap(WidgetTester tester, Offset at) async {
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
  }

  /// One finger moved by [by] in [steps] even steps, one frame apiece.
  Future<void> slowDrag(WidgetTester tester, Offset from, Offset by, {int steps = 40}) async {
    final finger = await tester.startGesture(from);
    for (var i = 0; i < steps; i++) {
      await finger.moveBy(by / steps.toDouble(), timeStamp: Duration(milliseconds: 16 * (i + 1)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Held still a moment: let go without a fling.
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up(timeStamp: Duration(milliseconds: 16 * steps + 200));
    await tester.pumpAndSettle();
  }

  testWidgets('at 1x a swipe turns the page', (tester) async {
    final a = picture('a');
    final b = picture('b');
    await open(tester, [a, b], a);
    expect(find.text('1 of 2'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('2 of 2'), findsOneWidget);
  });

  testWidgets('zoomed, a swipe pans the picture and does not turn the page', (tester) async {
    final a = picture('a');
    final b = picture('b');
    await open(tester, [a, b], a);
    await doubleTap(tester, centre);
    expect(scaleOf(tester), closeTo(PictureZoom.doubleTapScale, 0.01));

    // 2.5x of 800 is 2000 wide, centred: 600 to its right edge.
    await slowDrag(tester, centre, const Offset(-400, 0));

    expect(find.text('1 of 2'), findsOneWidget);
    // Less the slop the finger moves before the gesture is the picture's.
    expect(tester.getRect(find.byType(Image)).left, closeTo(-1000, 25));
  });

  testWidgets('a pan past the edge of a zoomed picture hands the same finger over to the pager', (tester) async {
    final a = picture('a');
    final b = picture('b');
    await open(tester, [a, b], a);
    await doubleTap(tester, centre);

    // 600 to the picture's right edge, then 500 of the 800 of the page.
    final finger = await tester.startGesture(centre);
    for (var i = 0; i < 55; i++) {
      await finger.moveBy(const Offset(-20, 0), timeStamp: Duration(milliseconds: 16 * (i + 1)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // The next page follows the finger while it is still down.
    expect(find.byType(ZoomablePicture), findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up(timeStamp: const Duration(milliseconds: 16 * 55 + 200));
    await tester.pumpAndSettle();

    expect(find.text('2 of 2'), findsOneWidget);
    expect(scaleOf(tester), closeTo(1, 0.01));

    // The picture left behind is back at 1x, and the pager takes a swipe
    // again.
    await tester.drag(find.byType(PageView), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    expect(scaleOf(tester), closeTo(1, 0.01));
  });

  testWidgets('a pan past the edge that comes back stays on the page', (tester) async {
    final a = picture('a');
    final b = picture('b');
    await open(tester, [a, b], a);
    await doubleTap(tester, centre);

    final finger = await tester.startGesture(centre);
    for (var i = 0; i < 40; i++) {
      await finger.moveBy(const Offset(-20, 0), timeStamp: Duration(milliseconds: 16 * (i + 1)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(20, 0), timeStamp: Duration(milliseconds: 16 * (i + 41)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up(timeStamp: const Duration(milliseconds: 16 * 60 + 200));
    await tester.pumpAndSettle();

    // 800 left took the picture to its edge and the pager 200 on; 400 back
    // took the pager home and the picture 200 back.
    expect(find.text('1 of 2'), findsOneWidget);
    expect(scaleOf(tester), closeTo(PictureZoom.doubleTapScale, 0.01));
    // Less the slop the finger moves before the gesture is the picture's.
    expect(tester.getRect(find.byType(Image)).left, closeTo(-1000, 25));
  });

  testWidgets('a drag down follows the finger and closes the viewer past the threshold', (tester) async {
    final a = picture('a');
    await open(tester, [a], a);

    final finger = await tester.startGesture(centre);
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(0, 15), timeStamp: Duration(milliseconds: 30 * (i + 1)));
      await tester.pump(const Duration(milliseconds: 30));
    }
    // Moved with the finger, the black page fading.
    expect(tester.getRect(find.byType(Image)).top, greaterThan(100));
    final background = tester.widget<ColoredBox>(
      find.descendant(of: viewer(), matching: find.byType(ColoredBox)).first,
    );
    expect(background.color.a, lessThan(1));

    await finger.up(timeStamp: const Duration(milliseconds: 330));
    await tester.pumpAndSettle();

    expect(viewer(), findsNothing);
  });

  testWidgets('a short drag down springs back', (tester) async {
    final a = picture('a');
    await open(tester, [a], a);

    await slowDrag(tester, centre, const Offset(0, 60), steps: 10);

    expect(viewer(), findsOneWidget);
    expect(tester.getRect(find.byType(Image)).top, 0);
  });

  testWidgets('a fling down closes the viewer from a short drag', (tester) async {
    final a = picture('a');
    await open(tester, [a], a);

    await tester.flingFrom(centre, const Offset(0, 60), 1500);
    await tester.pumpAndSettle();

    expect(viewer(), findsNothing);
  });

  testWidgets('a tap hides and shows the header, within the double-tap time', (tester) async {
    final a = picture('a');
    await open(tester, [a], a);
    double header() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first).opacity;
    expect(header(), 1);

    await tester.tapAt(centre);
    // Held while a second tap could still come.
    await tester.pump(const Duration(milliseconds: 100));
    expect(header(), 1);
    await tester.pump(kDoubleTapTimeout);
    expect(header(), 0);
    expect(scaleOf(tester), closeTo(1, 0.01));

    await tester.tapAt(centre);
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    expect(header(), 1);
  });

  testWidgets('a video page takes a drag down to close and nothing else of a picture', (tester) async {
    await open(tester, [video], video);
    expect(find.bySemanticsIdentifier(attachmentViewerVideoId), findsOneWidget);
    expect(find.byType(ZoomablePicture), findsNothing);
    double header() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first).opacity;

    // A tap is not held for a double tap there.
    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 160));
    expect(header(), 0);

    await slowDrag(tester, centre, const Offset(0, 200), steps: 10);

    expect(viewer(), findsNothing);
  });
}
