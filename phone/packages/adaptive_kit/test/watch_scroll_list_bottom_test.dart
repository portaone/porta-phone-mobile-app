import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'helpers/screen_presets.dart';

void main() {
  Widget wrap(Widget body) => MaterialApp(home: Scaffold(body: body));

  Widget list({AlignmentGeometry? alignment, double headHeight = 20, double choiceHeight = 48}) => WatchScrollList(
    childrenAlignment: alignment ?? Alignment.center,
    bottom: [SizedBox(key: const Key('choice'), height: choiceHeight)],
    children: [SizedBox(key: const Key('head'), height: headHeight, width: 40)],
  );

  group('WatchScrollList with a bottom', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset the choices sit on the bottom and the rest is centred above them', (tester) async {
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, wrap(list())), isEmpty);
        final padding = tester.element(find.byType(WatchScrollList)).watchListPadding();

        final choice = tester.getRect(find.byKey(const Key('choice')));
        final head = tester.getRect(find.byKey(const Key('head')));
        expect(choice.bottom, moreOrLessEquals(preset.size.height - padding.bottom));
        expect(head.center.dy, moreOrLessEquals((padding.top + choice.top) / 2));
      });

      testWidgets('on $preset childrenAlignment keeps the rest on top of the room', (tester) async {
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, wrap(list(alignment: Alignment.topCenter))), isEmpty);
        final padding = tester.element(find.byType(WatchScrollList)).watchListPadding();

        expect(tester.getRect(find.byKey(const Key('head'))).top, moreOrLessEquals(padding.top));
        expect(
          tester.getRect(find.byKey(const Key('choice'))).bottom,
          moreOrLessEquals(preset.size.height - padding.bottom),
        );
      });

      testWidgets('on $preset what does not fit scrolls as one column, the choices reached at its end', (tester) async {
        preset.apply(tester);
        final tall = list(alignment: Alignment.topCenter, headHeight: 200, choiceHeight: 120);
        expect(await pumpCollectingOverflows(tester, wrap(tall)), isEmpty);
        final padding = tester.element(find.byType(WatchScrollList)).watchListPadding();

        expect(tester.getRect(find.byKey(const Key('head'))).top, moreOrLessEquals(padding.top));
        expect(tester.getRect(find.byKey(const Key('choice'))).bottom, greaterThan(preset.size.height));

        await tester.drag(find.byType(WatchScrollList), const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byKey(const Key('choice'))).bottom,
          moreOrLessEquals(preset.size.height - padding.bottom),
        );
      });
    }
  });

  group('round face geometry', () {
    test('roundChordHalf is the radius at the centre and nothing at the edge and past it', () {
      expect(roundChordHalf(100, 0), 100);
      expect(roundChordHalf(100, 60), moreOrLessEquals(80));
      expect(roundChordHalf(100, 100), 0);
      expect(roundChordHalf(100, 140), 0);
    });

    testWidgets('on a round face the side inset follows the circle down to its middle', (tester) async {
      watchPresets.first.apply(tester);
      await tester.pumpWidget(wrap(const SizedBox()));
      final context = tester.element(find.byType(SizedBox));

      // A 192 face: radius 96.
      expect(context.watchSideInsetAt(0), 96);
      expect(context.watchSideInsetAt(96 - 57.6), moreOrLessEquals(96 - 76.8));
      expect(context.watchSideInsetAt(96), 0);
      expect(context.watchSideInsetAt(150), 0);
    });

    testWidgets('a rectangular face has no side inset', (tester) async {
      watchPresets[2].apply(tester);
      await tester.pumpWidget(wrap(const SizedBox()));

      expect(tester.element(find.byType(SizedBox)).watchSideInsetAt(10), 0);
    });
  });
}
