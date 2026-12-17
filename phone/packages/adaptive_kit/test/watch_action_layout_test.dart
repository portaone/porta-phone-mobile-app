import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'helpers/screen_presets.dart';

void main() {
  Widget wrap(Widget body) => MaterialApp(home: Scaffold(body: body));

  group('WatchActionLayout', () {
    Widget layout({VoidCallback? onPressed}) => WatchActionLayout(
      title: 'Data collection',
      content: const [Text('With your permission', key: Key('body'))],
      action: WatchAction(
        label: 'Continue',
        onPressed: onPressed,
        identifier: 'continue-id',
        buttonKey: const Key('continue'),
      ),
    );

    for (final preset in watchPresets) {
      testWidgets('on $preset the title opens the column and the action is the edge button', (tester) async {
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, wrap(layout(onPressed: () {}))), isEmpty);

        expect(find.widgetWithText(WatchTitle, 'Data collection'), findsOneWidget);
        final title = tester.getRect(find.byType(WatchTitle));
        expect(title.bottom, lessThan(tester.getRect(find.byKey(const Key('body'))).top));
        expect(
          find.descendant(of: find.byType(WatchEdgeButton), matching: find.byKey(const Key('continue'))),
          findsOneWidget,
        );
      });
    }

    testWidgets('plain text in the column takes the small body size', (tester) async {
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(tester, wrap(layout(onPressed: () {})));

      final context = tester.element(find.byKey(const Key('body')));
      final small = Theme.of(context).textTheme.bodySmall!.fontSize;
      expect(DefaultTextStyle.of(context).style.fontSize, small);
    });
  });

  group('WatchLink', () {
    testWidgets('carries its automation id on the node with its label and its tap', (tester) async {
      final handle = tester.ensureSemantics();
      watchPresets.first.apply(tester);
      await pumpCollectingOverflows(
        tester,
        wrap(
          Center(
            child: WatchLink(label: 'Read the terms', onPressed: () {}, identifier: 'termsLink'),
          ),
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsIdentifier('termsLink')),
        isSemantics(label: 'Read the terms', identifier: 'termsLink', hasTapAction: true),
      );
      handle.dispose();
    });
  });
}
