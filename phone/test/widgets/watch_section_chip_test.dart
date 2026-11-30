import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/widgets/widgets.dart';

import '../helpers/screen_presets.dart';

void main() {
  late List<String> shown;

  setUp(() => shown = []);

  Widget chip(String selected) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: WatchSectionChip(
          section: WatchSection(
            title: 'Voicemail',
            options: const ['All', 'New', 'Saved'],
            selected: selected,
            onSelected: shown.add,
          ),
          identifier: 'filter',
          label: (option) => option.toUpperCase(),
          icon: (option) => option == 'All' ? Icons.inbox : Icons.filter_list,
          semanticsLabel: (label) => 'Filter, currently $label',
        ),
      ),
    ),
  );

  for (final preset in watchPresets) {
    testWidgets('on $preset the chip names the option shown and is read by its own name', (tester) async {
      preset.apply(tester);
      final handle = tester.ensureSemantics();
      expect(await pumpCollectingOverflows(tester, chip('New')), isEmpty);

      expect(find.text('NEW'), findsOneWidget);
      // The pill draws it where the face has room for it.
      expect(tester.widget<WatchPillButton>(find.byType(WatchPillButton)).icon, Icons.filter_list);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier('filter')).getSemanticsData().label,
        'Filter, currently NEW',
      );
      handle.dispose();
    });
  }

  testWidgets('a tap shows the next option, the first after the last', (tester) async {
    watchPresets.first.apply(tester);
    await tester.pumpWidget(chip('New'));
    await tester.tap(find.byType(WatchPillButton));
    expect(shown, ['Saved']);

    await tester.pumpWidget(chip('Saved'));
    await tester.tap(find.byType(WatchPillButton));
    expect(shown, ['Saved', 'All']);
  });
}
