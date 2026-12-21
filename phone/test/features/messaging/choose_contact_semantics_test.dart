import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/widgets/choose_contact.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../helpers/helpers.dart';

class _MockContactsRepository extends Mock implements ContactsRepository {}

void main() {
  late _MockContactsRepository contactsRepository;

  Contact contact(int id, String name, ContactSourceType sourceType) => Contact(
    id: id,
    sourceType: sourceType,
    kind: ContactKind.visible,
    firstName: name,
    phones: [ContactPhone(id: id, number: '100$id', label: 'number', favorite: false)],
  );

  final ofThePhone = contact(1, 'Alice', ContactSourceType.local);
  final ofTheDirectory = contact(2, 'Bob', ContactSourceType.external);

  setUp(() {
    contactsRepository = _MockContactsRepository();
    when(() => contactsRepository.watchContacts('', ContactSourceType.local))
        .thenAnswer((_) => Stream.value([ofThePhone]));
    when(() => contactsRepository.watchContacts('', ContactSourceType.external))
        .thenAnswer((_) => Stream.value([ofTheDirectory]));
  });

  /// Opens the dialog the way its hosts do and returns what it was closed
  /// with, one entry per closing.
  Future<List<Contact?>> openDialog(
    WidgetTester tester, {
    ContactSourceType sourceType = ContactSourceType.external,
    List<ContactSourceType> sourceTypes = const [],
  }) async {
    final results = <Contact?>[];

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await showDialog<Contact>(
                  context: context,
                  builder: (_) => Dialog(
                    child: ChooseContact(
                      contactsRepository: contactsRepository,
                      sourceType: sourceType,
                      sourceTypes: sourceTypes,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    return results;
  }

  const both = [ContactSourceType.local, ContactSourceType.external];

  testWidgets('with two address books it lists one and names the switch between them', (tester) async {
    final handle = tester.ensureSemantics();

    await openDialog(tester, sourceType: ContactSourceType.external, sourceTypes: both);

    // The name, the id and the press are one node, and the name ends with
    // the book that is listed; the tooltip is the picker's own and repeats
    // the name.
    expectTapTargetSemantics(
      tester,
      find.bySemanticsIdentifier(contactsSourcePickerId),
      label: 'Contact source\nCloud PBX',
      identifier: contactsSourcePickerId,
      isButton: true,
      tooltip: 'Contact source',
    );
    // The switch says which book is listed, and only that book is.
    expect(find.descendant(of: find.byKey(contactsSourcePickerKey), matching: find.text('Cloud PBX')), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('Alice'), findsNothing);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    handle.dispose();
  });

  testWidgets('switching lists the other address book, and a contact picked there is what comes back', (tester) async {
    final handle = tester.ensureSemantics();

    final results = await openDialog(tester, sourceType: ContactSourceType.external, sourceTypes: both);

    await tapViaSemantics(tester, find.bySemanticsIdentifier(contactsSourcePickerId));
    await tester.pumpAndSettle();
    await tapViaSemantics(tester, find.text('Your phone').last);
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byKey(contactsSourcePickerKey), matching: find.text('Your phone')), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Bob'), findsNothing);

    await tapViaSemantics(tester, find.text('Alice'));
    await tester.pumpAndSettle();

    expect(results, [ofThePhone]);
    expect(find.byType(ChooseContact), findsNothing);

    handle.dispose();
  });

  testWidgets('with one address book there is no switch, and the book is the one asked for', (tester) async {
    final handle = tester.ensureSemantics();

    for (final (sourceTypes, sourceType, listed, absent) in [
      // What the other hosts of the dialog pass: no choice at all.
      (const <ContactSourceType>[], ContactSourceType.external, 'Bob', 'Alice'),
      (const [ContactSourceType.local], ContactSourceType.local, 'Alice', 'Bob'),
    ]) {
      final results = await openDialog(tester, sourceType: sourceType, sourceTypes: sourceTypes);

      expect(find.bySemanticsIdentifier(contactsSourcePickerId), findsNothing, reason: '$sourceTypes');
      expect(find.byKey(contactsSourcePickerKey), findsNothing, reason: '$sourceTypes');
      expect(find.text(listed), findsOneWidget, reason: '$sourceTypes');
      expect(find.text(absent), findsNothing, reason: '$sourceTypes');

      await tapViaSemantics(tester, find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(results, [null], reason: '$sourceTypes');
    }
    // Only the one book was ever asked for.
    verify(() => contactsRepository.watchContacts('', ContactSourceType.local)).called(1);
    verify(() => contactsRepository.watchContacts('', ContactSourceType.external)).called(1);

    handle.dispose();
  });
}
