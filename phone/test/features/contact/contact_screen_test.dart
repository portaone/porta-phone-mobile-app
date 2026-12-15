import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/features/contact/contact.dart';
import 'package:webtrit_phone/features/messaging/widgets/sms_sender_number_sheet.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'contact_screen_harness.dart';

void main() {
  late ContactScreenHarness harness;

  setUp(() => harness = ContactScreenHarness());

  Future<void> openPhoneMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
  }

  group('sending an SMS from the contact card', () {
    testWidgets('is offered when both sides have a number for it', (tester) async {
      harness.withUserSmsNumbers(['2002']);

      await harness.pump(
        tester,
        contact: buildContact(number: '1001', label: 'sms'),
      );
      await openPhoneMenu(tester);

      expect(find.text('Send sms message'), findsOneWidget);
    });

    testWidgets('is not offered when the account has no number to send from', (tester) async {
      // The action used to be listed anyway and simply did nothing when
      // pressed: the screen dropped the request because there was no sender.
      await harness.pump(
        tester,
        contact: buildContact(number: '1001', label: 'sms'),
      );
      await openPhoneMenu(tester);

      expect(find.text('Send sms message'), findsNothing);
    });

    testWidgets('opens the conversation from the number Core gives the account', (tester) async {
      // The card used to send from the numbers of the user record, which
      // PortaSwitch gives without a plus; the conversation knows the account's
      // numbers from Core, always with one, so nothing matched and the message
      // was dropped (WT-2094).
      harness.withUserSmsNumbers(['+16042000001']);

      await harness.pump(
        tester,
        contact: buildContact(number: '16042000002', label: 'sms'),
      );
      await openPhoneMenu(tester);
      await tester.tap(find.text('Send sms message'));
      await tester.pumpAndSettle();

      final route =
          verify(() => harness.router.navigate(captureAny())).captured.single as SmsConversationScreenPageRoute;
      expect(route.args?.firstNumber, '+16042000001');
      expect(route.args?.secondNumber, '+16042000002');
    });

    testWidgets('asks which number to send from when the account has several', (tester) async {
      // New chat asks the same; picking one quietly would send from a number
      // the user did not choose.
      harness.withUserSmsNumbers(['+16042000001', '+16042000003']);

      await harness.pump(
        tester,
        contact: buildContact(number: '16042000002', label: 'sms'),
      );
      await openPhoneMenu(tester);
      await tester.tap(find.text('Send sms message'));
      await tester.pumpAndSettle();

      expect(find.byType(SmsSenderNumberSheet), findsOneWidget);
      verifyNever(() => harness.router.navigate(any()));

      await tester.tap(find.text('+16042000003'));
      await tester.pumpAndSettle();

      final route =
          verify(() => harness.router.navigate(captureAny())).captured.single as SmsConversationScreenPageRoute;
      expect(route.args?.firstNumber, '+16042000003');
      expect(route.args?.secondNumber, '+16042000002');
    });

    testWidgets('opens nothing when the choice of number is dismissed', (tester) async {
      harness.withUserSmsNumbers(['+16042000001', '+16042000003']);

      await harness.pump(
        tester,
        contact: buildContact(number: '16042000002', label: 'sms'),
      );
      await openPhoneMenu(tester);
      await tester.tap(find.text('Send sms message'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(SmsSenderNumberSheet), findsNothing);
      verifyNever(() => harness.router.navigate(any()));
    });

    testWidgets('does not take the only number when the core keeps it from texts, and says why', (tester) async {
      // A toll-free number the core does not let send would open a
      // conversation that refuses every reply.
      harness.withUserSmsNumbers(['+18005550100']);

      await harness.pump(
        tester,
        contact: buildContact(number: '16042000002', label: 'sms'),
        smsSenderRules: const SmsSenderRules(smsTollFree: false),
      );
      await openPhoneMenu(tester);
      await tester.tap(find.text('Send sms message'));
      await tester.pumpAndSettle();

      expect(find.byType(SmsSenderNumberSheet), findsOneWidget);
      expect(find.text('This number cannot send texts'), findsOneWidget);
      await tester.tap(find.text('+18005550100'));
      await tester.pumpAndSettle();

      verifyNever(() => harness.router.navigate(any()));
    });
  });

  group('presence section of the contact card', () {
    testWidgets('names the registration for a contact nobody publishes a status for', (tester) async {
      // The mark in the lists is drawn from registration for such a contact;
      // the card is where the user can see what it was drawn from.
      await harness.pump(
        tester,
        contact: buildContact(registered: true, updatedAt: DateTime(2026, 11, 25, 12)),
        presenceViaSip: true,
      );

      expect(find.byType(PresenceInfoView), findsOneWidget);
      expect(find.text('Registered'), findsOneWidget);
      expect(find.text('Updated:'), findsOneWidget);
      expect(find.text('Source: PBX registration'), findsOneWidget);
    });

    testWidgets('is absent when nothing is known about the contact', (tester) async {
      await harness.pump(tester, contact: buildContact(), presenceViaSip: true);

      expect(find.byType(PresenceInfoView), findsNothing);
    });

    testWidgets('is absent for a contact of the phone book, whose registration means nothing', (tester) async {
      await harness.pump(
        tester,
        contact: buildContact(registered: true, sourceType: ContactSourceType.local),
        presenceViaSip: true,
      );

      expect(find.byType(PresenceInfoView), findsNothing);
    });

    testWidgets('is absent where the backend has no presence support', (tester) async {
      await harness.pump(tester, contact: buildContact(registered: true));

      expect(find.byType(PresenceInfoView), findsNothing);
    });
  });

  group('options of the contact card', () {
    testWidgets('are hidden while the backend offers no subscription', (tester) async {
      await harness.pump(tester, contact: buildContact());

      expect(find.byType(ContactSipSubscriptionOption), findsNothing);
    });

    testWidgets('a press anywhere on the row turns the option on', (tester) async {
      // Only the small box answered a press before, so the caption next to it
      // looked switchable and was not.
      await harness.pump(tester, contact: buildContact(), dialogsViaSip: true);

      await tester.tap(find.text('Subscribe to active calls via SIP (BLF/Dialogs)'));
      await tester.pump();

      verify(() => harness.contactBloc.add(const ContactSipSubscriptionToggled(true, SipSubscriptionType.blf)))
          .called(1);
    });

    testWidgets('a press on a row already on turns it off', (tester) async {
      final contact = buildContact(
        sipSubscriptions: [
          SipSubscription(
            type: SipSubscriptionType.blf,
            number: '1001',
            contactUserId: 'user-1',
            subscribedAt: DateTime(2024),
          ),
        ],
      );

      await harness.pump(tester, contact: contact, dialogsViaSip: true);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      verify(() => harness.contactBloc.add(const ContactSipSubscriptionToggled(false, SipSubscriptionType.blf)))
          .called(1);
    });

    testWidgets('the row is tall enough to be hit', (tester) async {
      await harness.pump(tester, contact: buildContact(), dialogsViaSip: true);

      // The whole row answers the press, so its height is the target height.
      expect(tester.getSize(find.byType(AgreementCheckbox)).height, greaterThanOrEqualTo(48));
    });

    testWidgets('the info button opens the explanation and keeps it up', (tester) async {
      await harness.pump(tester, contact: buildContact(), presenceViaSip: true);

      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();

      // The explanation used to be a tooltip that took itself away after ten
      // seconds; it now waits to be dismissed, and says which option it is about.
      expect(find.text('Subscribe to user status via SIP (Presence)'), findsWidgets);
      expect(find.textContaining('subscribe via SIP-Presence'), findsOneWidget);

      await tester.pump(const Duration(seconds: 30));
      expect(find.textContaining('subscribe via SIP-Presence'), findsOneWidget);

      await tester.tap(find.text('Ok'));
      await tester.pumpAndSettle();
      expect(find.textContaining('subscribe via SIP-Presence'), findsNothing);
    });
  });
}
