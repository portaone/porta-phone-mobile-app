import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/keypad/widgets/actionpad.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import '../../helpers/helpers.dart';

void main() {
  Widget buildTestable({
    List<String> callNumbers = const ['1001'],
    VoidCallback? onAudioCallPressed,
    VoidCallback? onVideoCallPressed,
    VoidCallback? onTransferPressed,
    VoidCallback? onInitiatedTransferPressed,
    VoidCallback? onBackspacePressed,
  }) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Actionpad(
          callNumbers: callNumbers,
          actionsEnabled: true,
          onAudioCallPressed: onAudioCallPressed,
          onVideoCallPressed: onVideoCallPressed,
          onTransferPressed: onTransferPressed,
          onInitiatedTransferPressed: onInitiatedTransferPressed,
          onBackspacePressed: onBackspacePressed,
        ),
      ),
    );
  }

  testWidgets('each action is announced by its name and targetable by its id', (tester) async {
    final handle = tester.ensureSemantics();

    final cases = <(String, String, Widget)>[
      (actionPadVoiceCallId, 'Audio call', buildTestable(onAudioCallPressed: () {}, onBackspacePressed: () {})),
      (actionPadVideoCallId, 'Video call', buildTestable(onAudioCallPressed: () {}, onVideoCallPressed: () {})),
      (actionPadBackspaceId, 'Backspace', buildTestable(onAudioCallPressed: () {}, onBackspacePressed: () {})),
      (actionPadTransferId, 'Transfer current call', buildTestable(onInitiatedTransferPressed: () {})),
    ];
    for (final (id, label, widget) in cases) {
      await tester.pumpWidget(widget);
      expectTapTargetSemantics(tester, find.bySemanticsIdentifier(id), label: label, identifier: id, isButton: true);
    }

    handle.dispose();
  });

  testWidgets('the overflow menu is named, opens through semantics, and its video call places the call', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();

    var called = false;
    await tester.pumpWidget(
      buildTestable(onAudioCallPressed: () {}, onVideoCallPressed: () => called = true, onTransferPressed: () {}),
    );

    expect(find.bySemanticsIdentifier(actionPadVideoCallId), findsNothing, reason: 'the menu stands in for it');
    final overflow = find.bySemanticsIdentifier(actionPadOverflowId);
    expectTapTargetSemantics(tester, overflow, label: 'More', identifier: actionPadOverflowId, isButton: true);

    // Activate through the semantics node - the path assistive technology
    // takes; a pointer tap can pass while this path hits a no-op.
    await tapViaSemantics(tester, overflow);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(PopupMenuItem<dynamic>, 'Transfer current call'), findsOneWidget);

    final video = find.bySemanticsIdentifier(actionPadOverflowVideoCallId);
    expect(tester.getSemantics(video), isSemantics(identifier: actionPadOverflowVideoCallId, label: 'Video call'));
    await tapViaSemantics(tester, video);
    await tester.pumpAndSettle();
    expect(called, isTrue);

    handle.dispose();
  });
}
