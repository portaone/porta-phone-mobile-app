import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/group_mms_message_view.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../helpers/helpers.dart';

void main() {
  const us = '+12025550101';
  final created = DateTime(2026, 9, 1, 12);

  GroupMmsMessage message(SendingStatus status, List<GroupMmsRecipient> recipients) => GroupMmsMessage(
    id: 900,
    idKey: 'k1',
    externalId: 'bw-1',
    conversationId: 31,
    fromPhoneNumber: us,
    sendingStatus: status,
    recipients: recipients,
    content: 'See you at 9',
    createdAt: created,
    updatedAt: created,
    deletedAt: null,
  );

  Widget app(GroupMmsMessage message) => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ListView(
        children: [
          GroupMmsMessageView(isMine: true, showSender: false, timeFormat: DateFormat('HH:mm'), message: message),
        ],
      ),
    ),
  );

  // The bubble puts the keyboard away first and waits for it on a timer.
  Future<void> open(WidgetTester tester, Finder bubble) async {
    await tester.tap(bubble);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('a message that missed a recipient says to how many, and a tap lists each one and why', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        message(SendingStatus.notDelivered, const [
          GroupMmsRecipient(phoneNumber: '+16127777777', sendingStatus: SendingStatus.delivered),
          GroupMmsRecipient(
            phoneNumber: '+16125555555',
            sendingStatus: SendingStatus.notDelivered,
            sendingFailure: DeliveryFailure(DeliveryFailureReason.cannotReceive),
          ),
        ]),
      ),
    );
    await tester.pump();

    expect(find.text('not delivered to 1'), findsOneWidget);

    await open(tester, find.text('See you at 9'));
    await tapViaSemantics(tester, find.bySemanticsIdentifier(groupMmsMessageMenuDeliveryId));
    await tester.pumpAndSettle();

    expect(find.text('Delivery'), findsOneWidget);
    expect(find.text('+16127777777'), findsOneWidget);
    expect(find.text('delivered'), findsOneWidget);
    expect(find.text('+16125555555'), findsOneWidget);
    expect(find.text('Cannot receive group messages'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a message our own number may not send says why once, not per recipient', (tester) async {
    await tester.pumpWidget(
      app(
        message(SendingStatus.notDelivered, const [
          GroupMmsRecipient(
            phoneNumber: '+16127777777',
            sendingStatus: SendingStatus.notDelivered,
            sendingFailure: DeliveryFailure(DeliveryFailureReason.senderNotAllowed),
          ),
          GroupMmsRecipient(
            phoneNumber: '+16127777790',
            sendingStatus: SendingStatus.notDelivered,
            sendingFailure: DeliveryFailure(DeliveryFailureReason.senderNotAllowed),
          ),
        ]),
      ),
    );
    await tester.pump();

    expect(find.text('not delivered'), findsOneWidget);
    expect(find.textContaining('not delivered to'), findsNothing);
    expect(find.text('Your number is not allowed to send texts. Contact your administrator.'), findsOneWidget);
  });

  testWidgets('a message every recipient got says so in one word', (tester) async {
    await tester.pumpWidget(
      app(
        message(SendingStatus.delivered, const [
          GroupMmsRecipient(phoneNumber: '+16127777777', sendingStatus: SendingStatus.delivered),
          GroupMmsRecipient(phoneNumber: '+16127777790', sendingStatus: SendingStatus.sent),
        ]),
      ),
    );
    await tester.pump();

    expect(find.text('delivered'), findsOneWidget);
    expect(find.textContaining('not delivered'), findsNothing);
  });
}
