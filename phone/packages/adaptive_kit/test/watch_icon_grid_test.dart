import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'helpers/screen_presets.dart';

void main() {
  Widget grid(int count) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: WatchIconGrid(
        title: 'PortaPhone',
        items: [
          for (var i = 0; i < count; i++)
            WatchIconGridItem(
              icon: const Icon(Icons.history),
              caption: 'Voicemail',
              buttonKey: ValueKey(i),
              emphasis: i == 0 ? WatchRoundEmphasis.filled : WatchRoundEmphasis.tonal,
              onPressed: () {},
            ),
        ],
      ),
    ),
  );

  // The drawn button, not its tap target, which is never under 48.
  Finder drawn(int i) => find.descendant(of: find.byKey(ValueKey(i)), matching: find.byType(Material)).first;

  for (final preset in watchPresets) {
    final round = preset.size.width == preset.size.height;

    testWidgets('on $preset 2, 3 and 6 cells fit the face without scrolling, two larger than three to a row', (
      tester,
    ) async {
      preset.apply(tester);
      final firstCellWidth = <int, double>{};

      for (final count in [2, 3, 6]) {
        expect(await pumpCollectingOverflows(tester, grid(count)), isEmpty, reason: '$count cells');

        final face = Offset.zero & preset.size;
        final centre = face.center;
        final radius = preset.size.shortestSide / 2;
        for (var i = 0; i < count; i++) {
          final button = tester.getRect(drawn(i));
          // The button and its caption below it, as one cell.
          final cell = Rect.fromLTRB(button.left, button.top, button.right, button.bottom + 14);
          expect(face.contains(cell.topLeft) && face.contains(cell.bottomRight), isTrue, reason: '$count: cell $i');
          expect(button.height, greaterThanOrEqualTo(36), reason: '$count: cell $i is a fingertip target');
          if (round) {
            for (final corner in [cell.topLeft, cell.topRight, cell.bottomLeft, cell.bottomRight]) {
              expect((corner - centre).distance, lessThan(radius), reason: '$count: cell $i corner $corner');
            }
          }
        }
        firstCellWidth[count] = tester.getSize(drawn(0)).width;
      }

      expect(firstCellWidth[2], greaterThan(firstCellWidth[6]!));
    });
  }
}
