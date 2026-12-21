import 'package:flutter_test/flutter_test.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/widgets/widgets.dart';

import '../helpers/stack_router.dart';

void main() {
  late SessionAppBarStrip strip;
  late StripAnchoredScrollController controller;

  setUp(() {
    strip = SessionAppBarStrip(child: const SizedBox());
    controller = StripAnchoredScrollController();
  });

  tearDown(() {
    strip.dispose();
    controller.dispose();
  });

  Future<void> pump(WidgetTester tester, {required int rows, ScrollPhysics? physics}) => tester.pumpWidget(
    MaterialApp(
      home: ChangeNotifierProvider<SessionAppBarStrip?>.value(
        value: strip,
        child: withRootStackRouter(
          Scaffold(
            appBar: const PageAppBar(title: Text('Screen')),
            body: StripScrollAnchor(
              controller: controller,
              child: ListView.builder(
                controller: controller,
                physics: physics,
                itemCount: rows,
                itemBuilder: (_, index) => SizedBox(height: 50, child: Text('row $index')),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  double topOf(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dy;

  testWidgets('the rows stay in place while the strip opens and closes', (tester) async {
    await pump(tester, rows: 100);
    controller.jumpTo(120);
    await tester.pump();
    final before = topOf(tester, 'row 5');

    for (final extent in [0.3, 0.7, 1.0]) {
      strip.extent = extent;
      await tester.pump();
      expect(topOf(tester, 'row 5'), before, reason: 'at extent $extent');
    }

    strip.extent = 0;
    await tester.pump();
    expect(topOf(tester, 'row 5'), before);
  });

  testWidgets('a list at its top scrolls too: what the strip covers is its first rows', (tester) async {
    await pump(tester, rows: 100);
    final before = topOf(tester, 'row 2');

    strip.extent = 1;
    await tester.pump();

    expect(topOf(tester, 'row 2'), before);
    expect(controller.offset, SessionAppBar.stripHeight);
  });

  testWidgets('a list too short to scroll moves with the strip', (tester) async {
    await pump(tester, rows: 2);
    final before = topOf(tester, 'row 0');

    strip.extent = 1;
    await tester.pump();

    expect(topOf(tester, 'row 0'), before + SessionAppBar.stripHeight);
    expect(controller.offset, 0);
  });

  testWidgets('a list pulled past its top stays under the finger while the strip moves', (tester) async {
    await pump(tester, rows: 100, physics: const BouncingScrollPhysics());
    final gesture = await tester.startGesture(tester.getCenter(find.byType(ListView)));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
    }
    expect(controller.offset, lessThan(0));
    final before = topOf(tester, 'row 0');

    for (final extent in [0.05, 0.1, 0.2]) {
      strip.extent = extent;
      await tester.pump();
      expect(topOf(tester, 'row 0'), closeTo(before, 0.5), reason: 'at extent $extent');
    }
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a drag in progress goes on while the strip opens, the rows in place', (tester) async {
    await pump(tester, rows: 100);
    controller.jumpTo(400);
    await tester.pump();
    final gesture = await tester.startGesture(tester.getCenter(find.byType(ListView)));
    await gesture.moveBy(const Offset(0, -40));
    await gesture.moveBy(const Offset(0, -100));
    await tester.pump();
    final row = topOf(tester, 'row 12');

    strip.extent = 0.5;
    await tester.pump();
    expect(topOf(tester, 'row 12'), row);

    final offset = controller.offset;
    await gesture.moveBy(const Offset(0, -100));
    await tester.pump();
    expect(controller.offset, offset + 100, reason: 'the finger still moves the list');
    await gesture.up();
  });

  testWidgets('a fling goes on while the strip opens, from where the rows were', (tester) async {
    await pump(tester, rows: 300);
    await tester.fling(find.byType(ListView), const Offset(0, -300), 1500);
    await tester.pump(const Duration(milliseconds: 100));
    final offset = controller.offset;

    strip.extent = 1;
    await tester.pump();
    expect(controller.offset, offset + SessionAppBar.stripHeight, reason: 'the rows stay in place');

    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.offset, greaterThan(offset + SessionAppBar.stripHeight), reason: 'the fling goes on');
    await tester.pumpAndSettle();
  });
}
