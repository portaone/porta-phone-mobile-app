import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'helpers/screen_presets.dart';

void main() {
  Widget wrap() {
    return MaterialApp(
      home: AdaptiveLayout(
        handset: (_) => const Text('handset', key: Key('handset')),
        watch: (_) => const Text('watch', key: Key('watch')),
        large: (_) => const Text('large', key: Key('large')),
      ),
    );
  }

  for (final (preset, expected) in [
    (watchPresets.first, 'watch'),
    (handsetPresets.first, 'handset'),
    (largePresets.first, 'large'),
  ]) {
    testWidgets('$preset gets the $expected arrangement only', (tester) async {
      preset.apply(tester);

      await tester.pumpWidget(wrap());

      for (final name in ['watch', 'handset', 'large']) {
        expect(find.byKey(Key(name)), name == expected ? findsOneWidget : findsNothing, reason: name);
      }
    });
  }
}
