import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

void main() {
  const registeredColor = Color(0xFF00AA00);
  const unregisteredColor = Color(0xFF888888);
  const availableColor = Color(0xFF11AA11);
  const unavailableColor = Color(0xFF999999);
  const busyColor = Color(0xFFCC2222);
  const diameter = 40.0;

  /// The share of the avatar a presence mark takes, as the app sets it in
  /// `LeadingAvatarStyle`. Named rather than spelled out at each expectation:
  /// the four copies of it went stale together the last time it changed.
  const markFactor = 0.4;

  Widget wrap(Widget badge, {required bool hybridPresenceSupport}) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        extensions: [
          RegisteredStatusStyles(
            primary: RegisteredStatusStyle(registered: registeredColor, unregistered: unregisteredColor),
          ),
          const LeadingAvatarStyles(
            primary: LeadingAvatarStyle(
              presenceBadge: PresenceBadgeStyle(
                availableColor: availableColor,
                unavailableColor: unavailableColor,
                busyColor: busyColor,
              ),
            ),
          ),
        ],
      ),
      home: Scaffold(
        body: PresenceViewParams(
          hybridPresenceSupport: hybridPresenceSupport,
          blfViaSipSupport: false,
          presenceViaSipSupport: false,
          child: Center(
            child: SizedBox(
              width: diameter,
              height: diameter,
              child: Stack(children: [Positioned.fill(child: badge)]),
            ),
          ),
        ),
      ),
    );
  }

  PresenceInfo presence({
    required bool available,
    List<PresenceActivity> activities = const [],
    PresenceInfoSource source = PresenceInfoSource.sip,
  }) {
    return PresenceInfo(
      id: 'id',
      number: 'number',
      available: available,
      note: '',
      statusIcon: null,
      device: null,
      timeOffsetMin: null,
      timestamp: null,
      activities: activities,
      source: source,
      arrivalTime: DateTime(2026),
    );
  }

  DialogInfo dialog(DialogState state) => DialogInfo(
    id: 'dlg-${state.name}',
    entityNumber: 'number',
    state: state,
    callId: 'call',
    direction: DialogDirection.recipient,
    localTag: 'lt',
    localNumber: 'number',
    localDisplayName: null,
    remoteTag: 'rt',
    remoteNumber: 'other',
    remoteDisplayName: null,
    arrivalVersion: '1',
    arrivalTime: DateTime(2026),
  );

  Color? markColor(WidgetTester tester) {
    final container = tester.widget<Container>(
      find.descendant(of: find.byType(SipPresenceIndicator), matching: find.byType(Container)),
    );
    return (container.decoration! as BoxDecoration).color;
  }

  Container dotOf(WidgetTester tester) {
    return tester.widget<Container>(
      find.descendant(of: find.byType(AvatarStatusBadge), matching: find.byType(Container)),
    );
  }

  Finder inMark(Finder what) => find.descendant(of: find.byType(SipPresenceIndicator), matching: what);

  group('AvatarStatusBadge without hybrid presence', () {
    testWidgets('draws the registration dot at the presence-mark size, ringed, on the avatar edge', (tester) async {
      await tester.pumpWidget(wrap(const AvatarStatusBadge(registered: true), hybridPresenceSupport: false));

      final dot = dotOf(tester);
      final decoration = dot.decoration! as BoxDecoration;
      expect(decoration.color, registeredColor);
      expect(tester.getSize(find.byWidget(dot)), const Size(diameter * markFactor, diameter * markFactor));
      // The ring is what lets the dot straddle the avatar edge: without it,
      // the half hanging over the row background reads as a partial dot.
      expect(decoration.border!.top.width, diameter * markFactor * 0.1);
      expect(find.byType(SipPresenceIndicator), findsNothing);

      final dotRect = tester.getRect(find.byWidget(dot));
      final avatar = tester.getRect(find.byType(AvatarStatusBadge));

      expect((dotRect.center - avatar.center).distance, closeTo(avatar.width / 2, 0.01));
      expect(dotRect.right, greaterThan(avatar.right));
      expect(find.bySemanticsLabel('Registered'), findsOneWidget);
    });

    testWidgets('colors the dot by registration state', (tester) async {
      await tester.pumpWidget(wrap(const AvatarStatusBadge(registered: false), hybridPresenceSupport: false));

      expect((dotOf(tester).decoration! as BoxDecoration).color, unregisteredColor);
      expect(find.bySemanticsLabel('Not registered'), findsOneWidget);
    });

    testWidgets('shows and says nothing without registration data', (tester) async {
      await tester.pumpWidget(wrap(const AvatarStatusBadge(), hybridPresenceSupport: false));

      expect(find.descendant(of: find.byType(AvatarStatusBadge), matching: find.byType(Container)), findsNothing);
      expect(find.byType(SipPresenceIndicator), findsNothing);
      expect(find.bySemanticsLabel('Registered'), findsNothing);
      expect(find.bySemanticsLabel('Not registered'), findsNothing);
    });
  });

  test('AvatarStatusBadge.maybe is null without status data, a badge when any input is present', () {
    expect(AvatarStatusBadge.maybe(), isNull);
    expect(AvatarStatusBadge.maybe(registered: false), isA<AvatarStatusBadge>());
    expect(AvatarStatusBadge.maybe(presenceInfo: const []), isA<AvatarStatusBadge>());
    expect(AvatarStatusBadge.maybe(dialogInfo: const []), isA<AvatarStatusBadge>());
  });

  testWidgets('with hybrid presence the mark sits on the avatar edge with the glyph inside it', (tester) async {
    await tester.pumpWidget(
      wrap(
        AvatarStatusBadge(
          presenceInfo: [
            presence(available: true, activities: const [PresenceActivity.busy]),
          ],
        ),
        hybridPresenceSupport: true,
      ),
    );

    final avatar = tester.getRect(find.byType(AvatarStatusBadge));
    final dot = tester.getRect(find.byType(SipPresenceIndicator));
    final icon = tester.getRect(find.descendant(of: find.byType(SipPresenceIndicator), matching: find.byType(Icon)));

    // The mark's centre sits ON the avatar's edge, so half of it hangs
    // outside the silhouette instead of covering the face; the glyph lives
    // inside the mark, because an icon laid over it would cut into the
    // outline and make the mark read smaller than it is.
    final avatarCentre = avatar.center;
    final radius = avatar.width / 2;
    final reach = (dot.center - avatarCentre).distance;
    expect(reach, closeTo(radius, 0.01));
    expect(dot.width, avatar.width * markFactor);
    expect(dot.right, greaterThan(avatar.right));
    expect(icon.left, greaterThanOrEqualTo(dot.left));
    expect(icon.top, greaterThanOrEqualTo(dot.top));
    expect(icon.right, lessThanOrEqualTo(dot.right));
    expect(icon.bottom, lessThanOrEqualTo(dot.bottom));
  });

  group('with hybrid presence the sources answer in order: direct, SIP, registration', () {
    testWidgets('a registered contact nobody publishes for is drawn as available, the colour alone', (tester) async {
      // A desk phone registers and takes calls without ever publishing a
      // status. Nothing published must not read as "cannot be reached".
      await tester.pumpWidget(
        wrap(const AvatarStatusBadge(registered: true, presenceInfo: []), hybridPresenceSupport: true),
      );

      expect(markColor(tester), availableColor);
      expect(
        tester.getSize(find.byType(SipPresenceIndicator)),
        const Size(diameter * markFactor, diameter * markFactor),
      );
      // Named for what is known - the phone is registered - not for the
      // conclusion the colour draws from it.
      expect(find.bySemanticsLabel('Registered'), findsOneWidget);
      expect(find.bySemanticsLabel('Available'), findsNothing);
      // Less is known, so less is drawn: nobody said "available", the
      // contact list said "registered".
      expect(inMark(find.byType(Icon)), findsNothing);
      expect(tester.widget<Container>(inMark(find.byType(Container))).child, isNull);
    });

    testWidgets('an unregistered contact nobody publishes for is drawn as unavailable, with nothing inside', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const AvatarStatusBadge(registered: false, presenceInfo: []), hybridPresenceSupport: true),
      );

      expect(markColor(tester), unavailableColor);
      expect(find.bySemanticsLabel('Not registered'), findsOneWidget);
      expect(find.bySemanticsLabel('Unavailable'), findsNothing);
      expect(inMark(find.byType(Icon)), findsNothing);
      // A solid disc: nothing is cut out of it or laid over it.
      expect(tester.widget<Container>(inMark(find.byType(Container))).child, isNull);
    });

    testWidgets('an avatar built from a contact asks all three sources, not the registration alone', (tester) async {
      // A picker or a call log that passed only the registration showed a
      // registered phone as reachable while its owner had published do not
      // disturb, contradicting the contact list beside it.
      final contact = Contact(
        id: 1,
        sourceType: ContactSourceType.external,
        kind: ContactKind.visible,
        registered: true,
        presenceInfo: [
          presence(available: false, activities: const [PresenceActivity.doNotDisturb]),
        ],
      );

      await tester.pumpWidget(wrap(AvatarStatusBadge.ofContact(contact)!, hybridPresenceSupport: true));

      expect(markColor(tester), busyColor);
      expect(find.bySemanticsLabel('Do not disturb'), findsOneWidget);
      expect(find.bySemanticsLabel('Registered'), findsNothing);
    });

    test('no contact, or one nothing is known about, gets no badge at all', () {
      final cases = <(String, Contact?)>[
        ('no contact', null),
        // No registration, no presence, no calls: nothing for a badge to say.
        ('nothing known', Contact(id: 1, sourceType: ContactSourceType.local, kind: ContactKind.visible)),
        // The badge draws nothing for a call that is not established, so a
        // badge mounted for it would be an empty one.
        (
          'a phone that is only ringing',
          Contact(
            id: 1,
            sourceType: ContactSourceType.external,
            kind: ContactKind.visible,
            dialogInfo: [dialog(DialogState.early)],
          ),
        ),
      ];
      for (final (reason, contact) in cases) {
        expect(AvatarStatusBadge.ofContact(contact), isNull, reason: reason);
      }
    });

    testWidgets('nothing known, nothing drawn', (tester) async {
      // No status, no call, no registration data: a mark here would paint
      // every such contact as offline, which nobody has said.
      await tester.pumpWidget(wrap(const AvatarStatusBadge(presenceInfo: []), hybridPresenceSupport: true));

      expect(find.byType(SipPresenceIndicator), findsNothing);
      expect(find.descendant(of: find.byType(AvatarStatusBadge), matching: find.byType(Container)), findsNothing);
      expect(find.bySemanticsLabel('Unavailable'), findsNothing);
    });

    testWidgets('an established call is drawn, for a contact nothing else is known about or not registered', (
      tester,
    ) async {
      for (final registered in [null, false]) {
        await tester.pumpWidget(
          wrap(
            AvatarStatusBadge(
              registered: registered,
              presenceInfo: const [],
              dialogInfo: [dialog(DialogState.confirmed)],
            ),
            hybridPresenceSupport: true,
          ),
        );

        expect(inMark(find.byIcon(Icons.phone_in_talk_rounded)), findsOneWidget, reason: 'registered: $registered');
      }
    });
  });

  testWidgets('the mark shows how much is known: a tick, a cross, or the glyph of an activity', (tester) async {
    final cases = <(String, PresenceInfo, void Function(String reason))>[
      (
        'a published available carries a tick',
        presence(available: true),
        (reason) => expect(inMark(find.byIcon(Icons.check_rounded)), findsOneWidget, reason: reason),
      ),
      (
        'a published unavailable carries a cross',
        presence(available: false),
        (reason) => expect(inMark(find.byIcon(Icons.close_rounded)), findsOneWidget, reason: reason),
      ),
      (
        'a published activity keeps its own glyph instead',
        presence(available: true, activities: const [PresenceActivity.vacation]),
        (reason) {
          expect(inMark(find.byType(Icon)), findsOneWidget, reason: reason);
          expect(inMark(find.byIcon(Icons.check_rounded)), findsNothing, reason: reason);
        },
      ),
    ];
    for (final (reason, info, check) in cases) {
      await tester.pumpWidget(wrap(AvatarStatusBadge(presenceInfo: [info]), hybridPresenceSupport: true));

      check(reason);
    }
  });

  testWidgets('the mark colours whether the contact can be called now', (tester) async {
    final cases = <(String, PresenceInfo, DialogInfo?, Color)>[
      (
        'do not disturb paints it busy',
        presence(available: true, activities: const [PresenceActivity.doNotDisturb]),
        null,
        busyColor,
      ),
      (
        'a published busy paints it busy as well',
        presence(available: true, activities: const [PresenceActivity.busy]),
        null,
        busyColor,
      ),
      (
        'an activity that is merely elsewhere stays available',
        presence(available: true, activities: const [PresenceActivity.vacation]),
        null,
        availableColor,
      ),
      (
        'an established call leaves the colour alone',
        presence(available: true),
        dialog(DialogState.confirmed),
        availableColor,
      ),
      ('a ringing call leaves the colour alone', presence(available: true), dialog(DialogState.early), availableColor),
      (
        'a contact publishing on-the-phone keeps the reachable colour',
        presence(available: true, activities: const [PresenceActivity.onThePhone]),
        null,
        availableColor,
      ),
      ('an unreachable contact stays unavailable', presence(available: false), null, unavailableColor),
      (
        'do not disturb outranks being unreachable',
        presence(available: false, activities: const [PresenceActivity.doNotDisturb]),
        null,
        busyColor,
      ),
    ];
    for (final (reason, info, call, color) in cases) {
      await tester.pumpWidget(
        wrap(AvatarStatusBadge(presenceInfo: [info], dialogInfo: [?call]), hybridPresenceSupport: true),
      );

      expect(markColor(tester), color, reason: reason);
    }
  });

  testWidgets('the mark says its state out loud', (tester) async {
    final cases = <(String, PresenceInfo, DialogInfo?, String, String?)>[
      (
        'an established call is announced as a call',
        presence(available: true),
        dialog(DialogState.confirmed),
        'On a call',
        null,
      ),
      (
        'a phone that is only ringing is not announced as a call',
        presence(available: true),
        dialog(DialogState.early),
        'Available',
        'On a call',
      ),
      (
        'a published activity is announced instead of the plain state',
        presence(available: true, activities: const [PresenceActivity.vacation]),
        null,
        'On vacation',
        null,
      ),
      (
        'do not disturb is announced even though it only changes the colour',
        presence(available: true, activities: const [PresenceActivity.doNotDisturb]),
        null,
        'Do not disturb',
        'Available',
      ),
      ('a plain available contact', presence(available: true), null, 'Available', null),
      ('a plain unavailable contact', presence(available: false), null, 'Unavailable', null),
    ];
    for (final (reason, info, call, said, notSaid) in cases) {
      await tester.pumpWidget(
        wrap(AvatarStatusBadge(presenceInfo: [info], dialogInfo: [?call]), hybridPresenceSupport: true),
      );

      expect(find.bySemanticsLabel(said), findsOneWidget, reason: reason);
      if (notSaid != null) expect(find.bySemanticsLabel(notSaid), findsNothing, reason: reason);
    }
  });
}
