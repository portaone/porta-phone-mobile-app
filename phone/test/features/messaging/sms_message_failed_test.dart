import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/sms_message_view.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../helpers/helpers.dart';

void main() {
  const us = '+12025550101';
  final created = DateTime(2026, 9, 1, 12);
  final sent = SmsMessage(
    id: 501,
    idKey: 'sent-1',
    externalId: null,
    conversationId: 7,
    fromPhoneNumber: us,
    toPhoneNumber: '+12025550103',
    sendingStatus: SendingStatus.sent,
    content: 'original text',
    createdAt: created,
    updatedAt: created,
    deletedAt: null,
  );
  late List<String> calls;
  setUp(() => calls = []);

  Widget app({SmsMessage? message, SmsOutboxMessageEntry? outboxMessage, SmsOutboxMessageDeleteEntry? delete}) =>
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(
            children: [
              SmsMessageView(
                userNumber: us,
                timeFormat: DateFormat('HH:mm'),
                message: message,
                outboxMessage: outboxMessage,
                outboxDeleteEntry: delete,
                handleDelete: (_) {},
                handleRetryFailed: (failure) => calls.add('retry $failure'),
                handleDiscardFailed: (failure) => calls.add('discard $failure'),
              ),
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

  const pending = SmsOutboxMessageEntry(
    idKey: 'k1',
    fromPhoneNumber: us,
    toPhoneNumber: '+12025550103',
    content: 'hello',
    conversationId: 7,
  );
  final failed = pending.incAttempt().toFailed().copyWith(createdAt: DateTime(2026, 9, 1, 9, 41));

  testWidgets('a message the carrier did not deliver says why, when the core knows', (tester) async {
    final undelivered = SmsMessage(
      id: 502,
      idKey: 'sent-2',
      externalId: 'bw-2',
      conversationId: 7,
      fromPhoneNumber: us,
      toPhoneNumber: '+12025550103',
      sendingStatus: SendingStatus.notDelivered,
      sendingFailure: const DeliveryFailure(DeliveryFailureReason.cannotReceive),
      content: 'to a landline',
      createdAt: created,
      updatedAt: created,
      deletedAt: null,
    );
    await tester.pumpWidget(app(message: undelivered));
    await tester.pump();

    expect(find.text('not delivered'), findsOneWidget);
    expect(find.text('This number cannot receive texts'), findsOneWidget);
    // A read tick would say it got there.
    expect(find.byIcon(Icons.done), findsNothing);
    expect(find.byIcon(Icons.done_all), findsNothing);
  });

  testWidgets('a message the core refused from a toll-free sender says why under Not sent', (tester) async {
    final refused = pending.incAttempt().toFailed('sms_toll_free');
    await tester.pumpWidget(app(outboxMessage: refused));
    await tester.pump();

    expect(find.text('Not sent'), findsOneWidget);
    expect(find.text('This number cannot send texts'), findsOneWidget);
  });

  testWidgets('a message still being sent shows the spinner and says no time', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(outboxMessage: pending));
    await tester.pump();

    expect(find.text('Not sent'), findsNothing);
    expect(find.bySemanticsIdentifier(chatMessageStatePendingId), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a failed message says it was not sent, at its time, and a tap offers Retry and Delete', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(outboxMessage: failed));
    await tester.pump();

    expect(find.text('Not sent'), findsOneWidget);
    expect(find.text('09:41'), findsOneWidget);
    expect(find.bySemanticsIdentifier(chatMessageStateFailedId), findsOneWidget);

    await open(tester, find.text('hello'));
    expect(find.text('Delete'), findsOneWidget);
    await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuRetryId));
    await tester.pumpAndSettle();

    expect(calls, ['retry ${SmsOutboxMessageFailure(failed)}']);
    handle.dispose();
  });

  testWidgets('a failed delete keeps the text, says the message was not deleted and offers Retry', (tester) async {
    final delete = const SmsOutboxMessageDeleteEntry(id: 501, idKey: 'sent-1', conversationId: 7).toFailed();
    await tester.pumpWidget(app(message: sent, delete: delete));

    expect(find.text('original text'), findsOneWidget);
    expect(find.text('Not deleted'), findsOneWidget);

    await open(tester, find.text('Not deleted'));
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(calls, ['discard ${SmsOutboxDeleteFailure(delete)}']);
  });
}
