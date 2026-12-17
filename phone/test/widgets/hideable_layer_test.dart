import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/widgets/widgets.dart';

void main() {
  Future<void> pumpLayer(WidgetTester tester, {required bool hidden, required VoidCallback onPressed}) {
    return tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Colors.black)),
            HideableLayer(
              hidden: hidden,
              padding: const EdgeInsets.only(top: 24, bottom: 16),
              child: Align(
                alignment: Alignment.topLeft,
                child: ElevatedButton(onPressed: onPressed, child: const Text('Hang up')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  group('HideableLayer', () {
    testWidgets('while shown, its content is visible, pressable and inset', (tester) async {
      var presses = 0;
      await pumpLayer(tester, hidden: false, onPressed: () => presses++);

      expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 1);
      expect(tester.getTopLeft(find.byType(ElevatedButton)).dy, 24);

      await tester.tap(find.text('Hang up'));
      expect(presses, 1);
    });

    testWidgets('while hidden, it is invisible and takes no taps', (tester) async {
      var presses = 0;
      await pumpLayer(tester, hidden: true, onPressed: () => presses++);
      await tester.pump(kThemeAnimationDuration);

      expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0);

      await tester.tap(find.text('Hang up'), warnIfMissed: false);
      expect(presses, 0, reason: 'an invisible layer that still answered taps would be a trap');
    });
  });
}
