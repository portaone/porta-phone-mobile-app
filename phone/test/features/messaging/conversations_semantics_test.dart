import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/features/conversations/widgets/conversations_new_button.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../helpers/helpers.dart';

void main() {
  Future<void> pump(WidgetTester tester, ConversationsTab tab) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ConversationsNewButton(tab: tab, onPressed: () {}),
        ),
      ),
    );
  }

  testWidgets('the button says what it starts on each tab', (tester) async {
    final handle = tester.ensureSemantics();

    // The icon is a plus sign: it says nothing on its own, and it means two
    // different things depending on the tab it sits on.
    for (final (tab, label) in [
      (ConversationsTab.chat, 'Start a new chat'),
      (ConversationsTab.sms, 'Write a new message'),
    ]) {
      await pump(tester, tab);

      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(conversationsNewId),
        label: label,
        identifier: conversationsNewId,
      );
    }

    handle.dispose();
  });
}
