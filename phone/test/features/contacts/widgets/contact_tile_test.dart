import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/contacts/widgets/contact_tile.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';

void main() {
  Widget buildTestable(Widget child, {bool blfViaSipSupport = false}) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PresenceViewParams(
        hybridPresenceSupport: false,
        blfViaSipSupport: blfViaSipSupport,
        presenceViaSipSupport: false,
        child: Scaffold(body: child),
      ),
    );
  }

  DialogInfo dialog(DialogState state) => DialogInfo(
    id: 'dlg-${state.name}',
    entityNumber: '1001',
    state: state,
    callId: 'call-1',
    direction: DialogDirection.initiator,
    localTag: 'lt',
    localNumber: '1001',
    localDisplayName: null,
    remoteTag: 'rt',
    remoteNumber: '1002',
    remoteDisplayName: 'Jane Roe',
    arrivalVersion: '1',
    arrivalTime: DateTime(2026, 8, 20),
  );

  ContactTile buildTile({
    VoidCallback? onTap,
    bool expanded = false,
    VoidCallback? onDialPressed,
    VoidCallback? onVideoCallPressed,
    VoidCallback? onChatPressed,
    VoidCallback? onCallLogPressed,
    VoidCallback? onViewContactPressed,
    String? copyNumber,
  }) {
    return ContactTile(
      displayName: 'John Doe',
      onTap: onTap,
      expanded: expanded,
      onDialPressed: onDialPressed,
      onVideoCallPressed: onVideoCallPressed,
      onChatPressed: onChatPressed,
      onCallLogPressed: onCallLogPressed,
      onViewContactPressed: onViewContactPressed,
      copyNumber: copyNumber,
    );
  }

  group('ContactTile expansion', () {
    testWidgets('collapsed tile hides the actions bar, expanded shows actions for non-null callbacks', (tester) async {
      await tester.pumpWidget(buildTestable(buildTile(onVideoCallPressed: () {}, onCallLogPressed: () {})));
      await tester.pumpAndSettle();

      expect(find.text('Video call'), findsNothing);
      expect(find.text('History'), findsNothing);
      expect(find.text('More'), findsNothing);

      await tester.pumpWidget(
        buildTestable(
          buildTile(
            expanded: true,
            onVideoCallPressed: () {},
            onCallLogPressed: () {},
            onViewContactPressed: () {},
            // overflow action so the More affordance is rendered
            copyNumber: '1001',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Video call'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('Contact'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.text('Message'), findsNothing);
    });

    testWidgets('expanded tile hides More when there are no overflow actions', (tester) async {
      await tester.pumpWidget(
        buildTestable(
          buildTile(expanded: true, onVideoCallPressed: () {}, onCallLogPressed: () {}, onViewContactPressed: () {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Video call'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('Contact'), findsOneWidget);
      expect(find.text('More'), findsNothing);
    });

    testWidgets('row tap calls onTap and not onDialPressed', (tester) async {
      var tapped = false;
      var dialed = false;
      await tester.pumpWidget(buildTestable(buildTile(onTap: () => tapped = true, onDialPressed: () => dialed = true)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('John Doe'));
      expect(tapped, isTrue);
      expect(dialed, isFalse);
    });
  });

  group('ContactTile favourites', () {
    Finder starOn(Finder tile) => find.descendant(of: tile, matching: find.byIcon(Icons.star));

    testWidgets('marks a favourite with a star beside the name', (tester) async {
      await tester.pumpWidget(
        buildTestable(const ContactTile(displayName: 'John Doe', favorite: true, markFavorite: true)),
      );
      await tester.pumpAndSettle();

      expect(starOn(find.byType(ContactTile)), findsOneWidget);

      // Beside the name rather than off in the actions: the star has to read
      // as part of who this is, and it is what makes a list narrowed to
      // favourites understandable from the unnarrowed one.
      final name = tester.getRect(find.text('John Doe'));
      final star = tester.getRect(starOn(find.byType(ContactTile)));
      expect(star.left, greaterThanOrEqualTo(name.right));
      expect(star.center.dy, moreOrLessEquals(name.center.dy, epsilon: 2));
    });

    testWidgets('leaves everyone else unmarked, and draws no star on the screen that keeps favourites apart', (
      tester,
    ) async {
      // On that screen the section a person is looking at already says they
      // are favourites, and a star on every row would say it a second time.
      for (final (favorite, markFavorite) in [(false, true), (true, false)]) {
        await tester.pumpWidget(
          buildTestable(ContactTile(displayName: 'John Doe', favorite: favorite, markFavorite: markFavorite)),
        );
        await tester.pumpAndSettle();

        expect(starOn(find.byType(ContactTile)), findsNothing, reason: 'favorite $favorite, mark $markFavorite');
      }
    });

    testWidgets('keeps the star when the name is too long for the row', (tester) async {
      // The name gives way, not the mark: a row wide enough to push the star
      // off the edge is the ordinary case on a phone, and losing it there
      // would lose it exactly where the list is hardest to read.
      const name = 'Bartholomew Maximilian Fitzgerald-Wintersgill the Third of Someplace Far';

      await tester.pumpWidget(buildTestable(const ContactTile(displayName: name, favorite: true, markFavorite: true)));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final tile = tester.getRect(find.byType(ContactTile));
      final star = tester.getRect(starOn(find.byType(ContactTile)));
      expect(star.right, lessThanOrEqualTo(tile.right));
    });
  });

  group('ContactTile call state', () {
    testWidgets('only an established call names who the contact is talking to, ringing or not beside it', (
      tester,
    ) async {
      final cases = [
        // A ringing call is not described as a conversation.
        ([dialog(DialogState.early)], findsNothing),
        ([dialog(DialogState.confirmed)], findsOneWidget),
        // A call still ringing next to an established one: the established one is picked.
        ([dialog(DialogState.early), dialog(DialogState.confirmed)], findsOneWidget),
      ];
      for (final (dialogs, matcher) in cases) {
        await tester.pumpWidget(
          buildTestable(ContactTile(displayName: 'John Doe', dialogInfo: dialogs), blfViaSipSupport: true),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Jane Roe'), matcher, reason: '${dialogs.map((d) => d.state.name)}');
      }
    });
  });
}
