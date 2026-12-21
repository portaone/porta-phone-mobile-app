import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/group_mms_message_view.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_body.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/sms_message_view.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../helpers/helpers.dart';
import 'conversation_screen_harness.dart';

/// The bubbles of these tests show files without reading any.
class _NoAttachments extends Mock implements AttachmentsRepository {}

const _us = '+12025550101';
const _them = '+12025550102';

void main() {
  final at = DateTime(2026, 12, 17, 9, 41);
  late List<String> calls;
  setUp(() => calls = []);

  // A document is a row, drawn without a download.
  const document = MessageAttachment(
    id: 'core-1',
    position: 0,
    kindName: 'document',
    statusName: 'ready',
    fileName: 'report.pdf',
    size: 100,
  );

  final file = OutboxAttachment(
    id: 'f1',
    position: 0,
    kind: AttachmentKind.document,
    fileName: 'report.pdf',
    sourcePath: 'f1/source.pdf',
    createdAt: at,
  );

  Widget wrap(Widget child) => RepositoryProvider<AttachmentsRepository>.value(
    value: _NoAttachments(),
    child: MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: ListView(children: [child])),
    ),
  );

  // The bubble puts the keyboard away first and waits for it on a timer; a
  // message on its way spins for good, so nothing here waits to settle.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> longPress(WidgetTester tester, Finder bubble) async {
    await tester.longPress(bubble);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder bubble) async {
    await tester.tap(bubble);
    await settle(tester);
  }

  group('an SMS bubble', () {
    final stored = SmsMessage(
      id: 7,
      idKey: 'm7',
      externalId: null,
      conversationId: 3,
      fromPhoneNumber: _them,
      toPhoneNumber: _us,
      sendingStatus: SendingStatus.delivered,
      content: '',
      createdAt: at,
      updatedAt: at,
      deletedAt: null,
      attachments: const [document],
    );

    SmsOutboxMessageEntry unsent({bool failed = false}) {
      final entry = SmsOutboxMessageEntry(
        idKey: 'k1',
        fromPhoneNumber: _us,
        toPhoneNumber: _them,
        content: '',
        conversationId: 3,
        createdAt: at,
        attachments: [file],
      );
      return failed ? entry.incAttempt().toFailed('mms_media_too_large') : entry;
    }

    Widget view({SmsMessage? message, SmsOutboxMessageEntry? outbox, bool senderAllowed = true}) => wrap(
      SmsMessageView(
        userNumber: _us,
        timeFormat: DateFormat('HH:mm'),
        message: message,
        outboxMessage: outbox,
        senderAllowed: senderAllowed,
        handleDelete: (_) {},
        handleRetryFailed: (_) => calls.add('retry'),
        handleDiscardFailed: (_) => calls.add('discard failed'),
        handleShare: (message) => calls.add('share ${message.id}'),
        handleDiscardUnsent: (entry) => calls.add('discard ${entry.idKey}'),
        handleChangeUnsent: (entry) => calls.add('change ${entry.idKey}'),
      ),
    );

    testWidgets('of files alone shows its files and no empty text, and offers Share', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(message: stored));

      expect(find.byType(MessageAttachmentsView), findsOneWidget);
      expect(find.byType(MessageBody), findsNothing);

      await longPress(tester, find.byType(MessageAttachmentsView));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuShareId));
      await settle(tester);

      expect(calls, ['share 7']);
      handle.dispose();
    });

    testWidgets('still on its way shows its files as they come, and Delete throws it away', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(outbox: unsent()));

      expect(find.byType(OutboxAttachmentsView), findsOneWidget);
      expect(find.byType(MessageBody), findsNothing);

      await longPress(tester, find.byType(OutboxAttachmentsView));
      // Nothing to change while it is on its way.
      expect(find.bySemanticsIdentifier(chatMessageMenuEditId), findsNothing);
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuDiscardId));
      await settle(tester);

      expect(calls, ['discard k1']);
      handle.dispose();
    });

    testWidgets('not sent offers Edit, which takes it back into the bar', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(outbox: unsent(failed: true)));

      expect(find.text('The files are too large for one message'), findsOneWidget);
      await tap(tester, find.byType(OutboxAttachmentsView));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuEditId));
      await settle(tester);

      expect(calls, ['change k1']);
      handle.dispose();
    });

    testWidgets('not sent from a number that may not send texts offers no Edit', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(outbox: unsent(failed: true), senderAllowed: false));

      await tap(tester, find.byType(OutboxAttachmentsView));

      expect(find.bySemanticsIdentifier(chatMessageMenuEditId), findsNothing);
      expect(find.bySemanticsIdentifier(chatMessageMenuDiscardId), findsOneWidget);
      handle.dispose();
    });
  });

  group('a group bubble', () {
    final stored = GroupMmsMessage(
      id: 7,
      idKey: null,
      externalId: null,
      conversationId: 10,
      fromPhoneNumber: _them,
      sendingStatus: SendingStatus.delivered,
      content: '',
      createdAt: at,
      updatedAt: at,
      deletedAt: null,
      attachments: const [document],
    );

    GroupMmsOutboxMessageEntry unsent({bool failed = false}) {
      final entry = GroupMmsOutboxMessageEntry(
        idKey: 'k1',
        fromPhoneNumber: _us,
        toPhoneNumbers: const [_them, '+12025550103'],
        content: '',
        conversationId: 10,
        createdAt: at,
        attachments: [file],
      );
      return failed ? entry.incAttempt().toFailed('too_many_attachments') : entry;
    }

    Widget view({GroupMmsMessage? message, GroupMmsOutboxMessageEntry? outbox, bool senderAllowed = true}) => wrap(
      GroupMmsMessageView(
        isMine: message == null,
        showSender: false,
        timeFormat: DateFormat('HH:mm'),
        message: message,
        outboxEntry: outbox,
        senderAllowed: senderAllowed,
        onRetry: (_) => calls.add('retry'),
        onDiscard: (entry) => calls.add('discard ${entry.idKey}'),
        onShare: (message) => calls.add('share ${message.id}'),
        onChange: (entry) => calls.add('change ${entry.idKey}'),
      ),
    );

    testWidgets('of files alone shows its files and no empty text, and offers Share', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(message: stored));

      expect(find.byType(MessageAttachmentsView), findsOneWidget);
      expect(find.byType(MessageBody), findsNothing);

      await longPress(tester, find.byType(MessageAttachmentsView));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuShareId));
      await settle(tester);

      expect(calls, ['share 7']);
      handle.dispose();
    });

    testWidgets('still on its way shows its files as they come, and Delete throws it away', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(outbox: unsent()));

      expect(find.byType(OutboxAttachmentsView), findsOneWidget);
      expect(find.byType(MessageBody), findsNothing);

      await longPress(tester, find.byType(OutboxAttachmentsView));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuDiscardId));
      await settle(tester);

      expect(calls, ['discard k1']);
      handle.dispose();
    });

    testWidgets('not sent says why and offers Edit, but not where the number may not send', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(view(outbox: unsent(failed: true)));

      expect(find.text('Too many files for one message'), findsOneWidget);
      await tap(tester, find.byType(OutboxAttachmentsView));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuEditId));
      await settle(tester);
      expect(calls, ['change k1']);

      await tester.pumpWidget(view(outbox: unsent(failed: true), senderAllowed: false));
      await tap(tester, find.byType(OutboxAttachmentsView));
      expect(find.bySemanticsIdentifier(chatMessageMenuEditId), findsNothing);
      handle.dispose();
    });
  });

  group('the bar of an SMS conversation', () {
    late MockMessagingBloc messagingBloc;

    setUp(() {
      messagingBloc = MockMessagingBloc();
      when(() => messagingBloc.state).thenReturn(
        MessagingState.initial(
          'u1',
          MockPhoenixSocket(),
          const MessagingConfig(
            coreSmsSupport: true,
            coreChatsSupport: false,
            tabEnabled: true,
            groupChatSupport: false,
            contactInfoVideoCallSupport: false,
          ),
        ).copyWith(status: ConnectionStatus.connected),
      );
    });

    Future<void> pumpList(WidgetTester tester, {required bool senderAllowed}) async {
      await tester.pumpWidget(
        RepositoryProvider<AppTime>.value(
          value: AppTime(is24HourFormat: true),
          child: MultiBlocProvider(
            providers: [
              BlocProvider<MessagingBloc>.value(value: messagingBloc),
              BlocProvider(create: (_) => SmsTypingCubit(MockPhoenixSocket())),
            ],
            child: MaterialApp(
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: SmsMessageListView(
                  userId: 'u1',
                  userNumber: _us,
                  senderAllowed: senderAllowed,
                  messages: const [],
                  outboxMessages: const [],
                  outboxMessageDeletes: const [],
                  readCursors: const [],
                  fetchingHistory: false,
                  historyEndReached: true,
                  onSendMessage: (_, _) {},
                  onDelete: (_) {},
                  onRetryFailed: (_) {},
                  onDiscardFailed: (_) {},
                  userReadedUntilUpdate: (_) {},
                  onFetchHistory: () async {},
                  attachments: const AttachmentsInfo(kinds: ['image', 'video'], maxCount: 10, maxMessageSize: 512000),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('offers to attach files where an SMS carries them', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpList(tester, senderAllowed: true);

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachId)),
        isSemantics(label: 'Attach a file', identifier: messageAttachId, isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('gives way to the notice, attach control and all, where the number may not send', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpList(tester, senderAllowed: false);

      expect(find.bySemanticsIdentifier(messageAttachId), findsNothing);
      expect(find.bySemanticsIdentifier(smsReadOnlyNoticeId), findsOneWidget);
      handle.dispose();
    });
  });
}
