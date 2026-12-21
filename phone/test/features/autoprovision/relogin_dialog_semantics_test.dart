import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/autoprovision/autoprovision.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import '../../helpers/helpers.dart';

void main() {
  /// Opens the dialog and hands back the answer it was closed with.
  Future<Future<bool?> Function()> open(WidgetTester tester) async {
    bool? answer;
    var answered = false;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                answer = await showDialog<bool>(context: context, builder: (_) => const ReloginDialog());
                answered = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    return () async {
      await tester.pumpAndSettle();
      expect(answered, isTrue, reason: 'the dialog never came back to the caller');
      return answer;
    };
  }

  testWidgets('confirm and decline are named, found by their identifiers and answer as they say', (tester) async {
    final handle = tester.ensureSemantics();

    for (final (id, label, expected) in [
      (autoprovisionReloginConfirmButtonId, 'Confirm', true),
      (autoprovisionReloginDeclineButtonId, 'Decline', false),
    ]) {
      final answer = await open(tester);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      final button = find.bySemanticsIdentifier(id);
      expectTapTargetSemantics(tester, button, label: label, identifier: id);

      await tapViaSemantics(tester, button);

      expect(await answer(), expected);
      expect(find.byType(AlertDialog), findsNothing);
    }

    handle.dispose();
  });
}
