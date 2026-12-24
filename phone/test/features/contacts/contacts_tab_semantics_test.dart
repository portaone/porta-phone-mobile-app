import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../../helpers/helpers.dart';
import 'contacts_tab_harness.dart';

/// The rows of both address books as automation reaches them: every row by its
/// place in the list, and the opened row's way to the person's card.
void main() {
  final anna = buildListContact(id: 1, name: 'Anna');
  final bob = buildListContact(id: 2, name: 'Bob');

  late ContactsTabHarness harness;

  setUp(() => harness = ContactsTabHarness());

  Future<void> expectNumberedRows(WidgetTester tester, String id) async {
    for (final (identifier, name) in [(id, 'Anna'), ('${id}2', 'Bob')]) {
      final row = find.bySemanticsIdentifier(identifier);
      // The avatar draws the person's initial ahead of the name.
      expectTapTargetSemantics(tester, row, label: '${name[0]}\n$name', identifier: identifier);

      expect(find.bySemanticsIdentifier(callTileViewContactId), findsNothing);
      await tapViaSemantics(tester, row);
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(callTileViewContactId), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(of: find.text(name), matching: find.byType(CallTile)),
          matching: find.byType(CallTileActionsBar),
        ),
        findsOneWidget,
      );

      await tapViaSemantics(tester, row);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('the rows of the cloud book are numbered and open by their id', (tester) async {
    final handle = tester.ensureSemantics();
    await harness.pumpExternal(tester, contacts: [anna, bob]);
    await expectNumberedRows(tester, contactsExtContactTileId);
    handle.dispose();
  });

  testWidgets('the rows of the phone book are numbered and open by their id', (tester) async {
    final handle = tester.ensureSemantics();
    await harness.pumpLocal(tester, contacts: [anna, bob]);
    await expectNumberedRows(tester, contactsLocalContactTileId);
    handle.dispose();
  });
}
