import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/scroll_to_bottom.dart';

/// The contrast ratio of two colours, 1 for the same colour up to 21.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('the jump-to-bottom mark stands out from its disc in the ${brightness.name} theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ScrollToBottomButton(true, () {})),
        ),
      );
      await tester.pumpAndSettle();

      final disc = tester.widget<Container>(
        find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration),
      );
      final mark = tester.widget<RichText>(find.descendant(of: find.byType(Icon), matching: find.byType(RichText)));

      // Graphical objects need at least 3:1 to be told from what is around them.
      expect(_contrast((disc.decoration! as BoxDecoration).color!, mark.text.style!.color!), greaterThanOrEqualTo(3));
    });
  }
}
