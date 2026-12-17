import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'helpers/screen_presets.dart';

void main() {
  group('FormFactor.fromSize', () {
    test('every preset, and a phone or a tablet lying down, gets its class', () {
      final cases = <String, (Size, FormFactor)>{
        for (final preset in watchPresets) '$preset': (preset.size, FormFactor.watch),
        for (final preset in handsetPresets) '$preset': (preset.size, FormFactor.handset),
        for (final preset in largePresets) '$preset': (preset.size, FormFactor.large),
        'a phone lying down stays a handset': (const Size(874, 402), FormFactor.handset),
        'a tablet lying down stays large': (const Size(1180, 820), FormFactor.large),
      };

      for (final MapEntry(key: description, value: (size, formFactor)) in cases.entries) {
        expect(FormFactor.fromSize(size), formFactor, reason: description);
      }
    });

    test('a window short on one side only is not a watch', () {
      // A phone in split screen lying down: low, but as wide as the phone.
      expect(FormFactor.fromSize(const Size(874, 200)), FormFactor.handset);
    });

    test('the watch boundary belongs to the handset', () {
      const edge = FormFactorBreakpoints.watchMaxSide;
      expect(FormFactor.fromSize(const Size(edge - 1, edge - 1)), FormFactor.watch);
      expect(FormFactor.fromSize(const Size(edge - 1, edge)), FormFactor.handset);
    });

    test('the large boundary belongs to large', () {
      const edge = FormFactorBreakpoints.largeMinShortestSide;
      expect(FormFactor.fromSize(const Size(edge - 1, 1000)), FormFactor.handset);
      expect(FormFactor.fromSize(const Size(edge, 1000)), FormFactor.large);
    });
  });

  test('FormFactor.resolve: a class gets its own value, or falls back to the handset one', () {
    expect(FormFactor.watch.resolve(handset: 'h', watch: 'w', large: 'l'), 'w');
    expect(FormFactor.handset.resolve(handset: 'h', watch: 'w', large: 'l'), 'h');
    expect(FormFactor.large.resolve(handset: 'h', watch: 'w', large: 'l'), 'l');
    expect(FormFactor.watch.resolve(handset: 'h'), 'h');
    expect(FormFactor.large.resolve(handset: 'h'), 'h');
  });
}
