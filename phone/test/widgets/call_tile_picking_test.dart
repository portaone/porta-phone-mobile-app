import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/call/call_tile.dart';

// What the trailing end of a row offers while somebody is being chosen. Before
// this, taking the dial button away left the overflow menu in its place, and
// that menu still offered to call, to message and to hand a call over - on a
// row the person was there to choose.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  CallTile tile({DestinationPickOffer? pick, VoidCallback? onDialPressed}) => CallTile(
    leading: const SizedBox.square(dimension: 40),
    name: 'Iryna Shevchuk',
    callNumbers: const [],
    expanded: false,
    onTap: () {},
    onDialPressed: onDialPressed,
    pick: pick,
    onAudioCallPressed: () {},
    onVideoCallPressed: () {},
    onChatPressed: () {},
  );

  testWidgets('a row that answers the choice offers it and nothing else, and pressing it reports the choice', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var called = false;
    await tester.pumpWidget(
      wrap(
        tile(
          pick: DestinationPickOffer(
            icon: Icons.forward_to_inbox,
            label: 'Forward to Iryna',
            onPressed: () => called = true,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.forward_to_inbox), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    expect(find.byIcon(Icons.call), findsNothing);
    // The mark and the name come from whoever is asking.
    expect(find.bySemanticsLabel('Forward to Iryna'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.forward_to_inbox));
    expect(called, isTrue);

    handle.dispose();
  });

  testWidgets('a row that does not answer it offers nothing at all', (tester) async {
    // Not the menu either: it was the only thing left to press on a row the
    // purpose had already refused.
    await tester.pumpWidget(
      wrap(
        tile(
          pick: const DestinationPickOffer(icon: Icons.forward_to_inbox, label: 'Forward to Iryna'),
        ),
      ),
    );

    expect(find.byIcon(Icons.forward_to_inbox), findsNothing);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    expect(find.byIcon(Icons.call), findsNothing);
  });
}
