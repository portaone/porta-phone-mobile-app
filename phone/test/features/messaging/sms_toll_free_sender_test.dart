import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_bar.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../helpers/helpers.dart';
import 'conversation_screen_harness.dart';

const _tollFree = '+18005550100';
const _local = '+12025550101';

class _MockGroupMmsConversationCubit extends MockCubit<GroupMmsConversationState>
    implements GroupMmsConversationCubit {}

class _MockSessionRepository extends Mock implements SessionRepository {}

/// What the messaging bloc says about the core, with [senderRules] and what
/// an SMS and a group message may carry.
MessagingState _messagingState(
  SmsSenderRules senderRules, {
  AttachmentsInfo? smsAttachments,
  AttachmentsInfo? groupMmsAttachments,
}) => MessagingState.initial(
  'user-1',
  MockPhoenixSocket(),
  MessagingConfig(
    coreSmsSupport: true,
    coreChatsSupport: false,
    tabEnabled: true,
    groupChatSupport: false,
    contactInfoVideoCallSupport: false,
    coreGroupMmsSupport: true,
    coreGroupMmsAvailable: true,
    groupMmsMaxRecipients: 10,
    senderRules: senderRules,
    smsAttachments: smsAttachments,
    groupMmsAttachments: groupMmsAttachments,
  ),
).copyWith(status: ConnectionStatus.connected);

void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  group('the bottom of an SMS conversation', () {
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

    Future<void> pumpList(
      WidgetTester tester, {
      required bool senderAllowed,
      List<SmsOutboxMessageEntry> outboxMessages = const [],
    }) async {
      await tester.pumpWidget(
        RepositoryProvider<AppTime>.value(
          value: AppTime(is24HourFormat: true),
          child: MultiBlocProvider(
            providers: [
              BlocProvider<MessagingBloc>.value(value: messagingBloc),
              BlocProvider(create: (_) => SmsTypingCubit(MockPhoenixSocket())),
            ],
            child: wrap(
              SmsMessageListView(
                userId: 'u1',
                userNumber: _tollFree,
                senderAllowed: senderAllowed,
                messages: const [],
                outboxMessages: outboxMessages,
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
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('is the message field where the user number may send texts', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpList(tester, senderAllowed: true);

      expect(find.bySemanticsIdentifier(messageInputId), findsOneWidget);
      expect(find.bySemanticsIdentifier(smsReadOnlyNoticeId), findsNothing);

      handle.dispose();
    });

    testWidgets('says why instead where the user number may not send texts', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpList(tester, senderAllowed: false);

      expect(find.bySemanticsIdentifier(messageInputId), findsNothing);
      expect(find.bySemanticsIdentifier(smsReadOnlyNoticeId), findsOneWidget);
      expect(find.text('Texts cannot be sent from your toll-free number.'), findsOneWidget);

      handle.dispose();
    });

    testWidgets('offers a message that was not sent Delete and no Retry where the number may not send', (tester) async {
      final handle = tester.ensureSemantics();
      final failed = const SmsOutboxMessageEntry(
        idKey: 'k1',
        fromPhoneNumber: _tollFree,
        toPhoneNumber: '+12025550103',
        content: 'hello',
        conversationId: 7,
      ).incAttempt().toFailed('sms_toll_free').copyWith(createdAt: DateTime(2026, 9, 1, 9, 41));

      // The list lays its rows out on another isolate.
      await tester.runAsync(() async {
        await pumpList(tester, senderAllowed: false, outboxMessages: [failed]);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();

      expect(find.text('Not sent'), findsOneWidget);
      await tester.tap(find.text('hello'));
      // The bubble puts the keyboard away first and waits for it on a timer.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.bySemanticsIdentifier(chatMessageMenuDiscardId), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.bySemanticsIdentifier(chatMessageMenuRetryId), findsNothing);

      handle.dispose();
    });
  });

  // Each conversation screen asks the rule of what it sends: an SMS whether
  // the number may send texts, a group whether it may send group messages.
  group('the rule a conversation screen reads', () {
    late ConversationScreenHarness harness;
    late _MockGroupMmsConversationCubit groupCubit;
    late _MockSessionRepository sessionRepository;

    setUp(() {
      harness = ConversationScreenHarness();
      groupCubit = _MockGroupMmsConversationCubit();
      sessionRepository = _MockSessionRepository();
      when(() => sessionRepository.getCurrent()).thenReturn(const Session());
      when(() => harness.smsRepository.watchUserSmsNumbers())
          .thenAnswer((_) => Stream<List<String>>.value(const [_tollFree]));
      when(() => harness.smsConversationCubit.state)
          .thenReturn(const SCSReady((firstNumber: _tollFree, secondNumber: '+12025550103', recipientId: null)));
      when(() => groupCubit.state).thenReturn(
        const GroupMmsConversationState(
          numbers: ['+12025550103', '+12025550104', _tollFree],
          status: GroupMmsConversationStatus.ready,
        ),
      );
    });

    Future<void> pumpSms(WidgetTester tester) async {
      await tester.pumpWidget(harness.wrap(const SmsConversationScreen()));
      await tester.pump();
    }

    Future<void> pumpGroup(WidgetTester tester) async {
      await tester.pumpWidget(
        harness.wrap(
          RepositoryProvider<SessionRepository>.value(
            value: sessionRepository,
            child: BlocProvider<GroupMmsConversationCubit>.value(
              value: groupCubit,
              child: const GroupMmsConversationScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('texts forbidden, groups allowed: the SMS says why, the group takes a reply', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => harness.messagingBloc.state).thenReturn(_messagingState(const SmsSenderRules(smsTollFree: false)));

      await pumpSms(tester);
      expect(find.bySemanticsIdentifier(smsReadOnlyNoticeId), findsOneWidget);
      expect(find.bySemanticsIdentifier(messageInputId), findsNothing);

      await pumpGroup(tester);
      expect(find.bySemanticsIdentifier(messageInputId), findsOneWidget);
      expect(find.bySemanticsIdentifier(groupMmsReadOnlyNoticeId), findsNothing);

      handle.dispose();
    });

    testWidgets('groups forbidden, texts allowed: the SMS takes a reply, the group says why', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => harness.messagingBloc.state)
          .thenReturn(_messagingState(const SmsSenderRules(groupMmsTollFree: false)));

      await pumpSms(tester);
      expect(find.bySemanticsIdentifier(messageInputId), findsOneWidget);
      expect(find.bySemanticsIdentifier(smsReadOnlyNoticeId), findsNothing);

      await pumpGroup(tester);
      expect(find.bySemanticsIdentifier(groupMmsReadOnlyNoticeId), findsOneWidget);
      expect(find.bySemanticsIdentifier(messageInputId), findsNothing);

      handle.dispose();
    });

    testWidgets('a group of the user\'s toll-free and local numbers takes a reply from the local one', (tester) async {
      final handle = tester.ensureSemantics();
      // The toll-free number comes first in the group and among the user's.
      const local = '+19404060052';
      when(() => harness.messagingBloc.state)
          .thenReturn(_messagingState(const SmsSenderRules(groupMmsTollFree: false)));
      when(() => harness.smsRepository.watchUserSmsNumbers())
          .thenAnswer((_) => Stream<List<String>>.value(const [_tollFree, local]));
      when(() => groupCubit.state).thenReturn(
        const GroupMmsConversationState(
          numbers: ['+12025550103', _tollFree, local],
          status: GroupMmsConversationStatus.ready,
        ),
      );
      when(() => groupCubit.sendMessage(any(), any())).thenAnswer((_) async => true);

      await pumpGroup(tester);

      expect(find.bySemanticsIdentifier(groupMmsReadOnlyNoticeId), findsNothing);
      final field = find.bySemanticsIdentifier(messageInputId);
      expect(field, findsOneWidget);

      await tester.enterText(find.byType(TextField), 'hello all');
      // The send arrow fades in with the first letter.
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageSendId));
      await tester.pump();

      verify(() => groupCubit.sendMessage('hello all', local)).called(1);

      handle.dispose();
    });
  });

  // A provider takes less from a toll-free number: the screen hands the bar
  // and the cubit the size of the number the message goes from.
  group('the size of a message a conversation screen reads', () {
    late ConversationScreenHarness harness;
    late _MockGroupMmsConversationCubit groupCubit;
    late _MockSessionRepository sessionRepository;

    setUp(() {
      harness = ConversationScreenHarness();
      groupCubit = _MockGroupMmsConversationCubit();
      sessionRepository = _MockSessionRepository();
      when(() => sessionRepository.getCurrent()).thenReturn(const Session());
      when(() => harness.smsRepository.watchUserSmsNumbers())
          .thenAnswer((_) => Stream<List<String>>.value(const [_tollFree]));
      when(() => harness.smsConversationCubit.state)
          .thenReturn(const SCSReady((firstNumber: _tollFree, secondNumber: '+12025550103', recipientId: null)));
      when(() => groupCubit.state).thenReturn(
        const GroupMmsConversationState(
          numbers: ['+12025550103', '+12025550104', _tollFree],
          status: GroupMmsConversationStatus.ready,
        ),
      );
      when(() => harness.messagingBloc.state).thenReturn(
        _messagingState(
          const SmsSenderRules(),
          smsAttachments: const AttachmentsInfo(
            kinds: ['image'],
            maxMessageSize: 500000,
            tollFreeMaxMessageSize: 300000,
          ),
          groupMmsAttachments: const AttachmentsInfo(
            kinds: ['image'],
            maxMessageSize: 400000,
            tollFreeMaxMessageSize: 200000,
          ),
        ),
      );
    });

    AttachmentsInfo? barLimits(WidgetTester tester) => tester.widget<ComposeBar>(find.byType(ComposeBar)).attachments;

    testWidgets('an SMS from a toll-free number has the toll-free size in its bar', (tester) async {
      await tester.pumpWidget(harness.wrap(const SmsConversationScreen()));
      await tester.pump();

      expect(barLimits(tester)?.maxMessageSize, 300000);
    });

    testWidgets('a group message from a toll-free number has the toll-free size, in the bar and at send', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      when(
        () => groupCubit.sendMessage(
          any(),
          any(),
          files: any(named: 'files'),
          limits: any(named: 'limits'),
        ),
      ).thenAnswer((_) async => true);
      await tester.pumpWidget(
        harness.wrap(
          RepositoryProvider<SessionRepository>.value(
            value: sessionRepository,
            child: BlocProvider<GroupMmsConversationCubit>.value(
              value: groupCubit,
              child: const GroupMmsConversationScreen(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(barLimits(tester)?.maxMessageSize, 200000);

      await tester.enterText(find.byType(TextField), 'hello all');
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageSendId));
      await tester.pump();

      final limits =
          verify(
                () => groupCubit.sendMessage(
                  'hello all',
                  _tollFree,
                  files: any(named: 'files'),
                  limits: captureAny(named: 'limits'),
                ),
              ).captured.single
              as AttachmentsInfo?;
      expect(limits?.maxMessageSize, 200000);

      handle.dispose();
    });
  });

  group('the choice of the number a new SMS is sent from', () {
    Future<List<String?>> pumpSheet(WidgetTester tester, {required List<String> blocked}) async {
      final picked = <String?>[];
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked.add(
                await SmsSenderNumberSheet.show(
                  context,
                  numbers: const [_tollFree, _local],
                  blocked: blocked,
                  blockedNote: 'This number cannot send texts',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return picked;
    }

    testWidgets('lists a number that may not send it, disabled with the reason, and picks another', (tester) async {
      final handle = tester.ensureSemantics();

      final picked = await pumpSheet(tester, blocked: const [_tollFree]);

      expect(find.text('This number cannot send texts'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(smsSenderNumberId(_tollFree))),
        isSemantics(
          label: '$_tollFree\nThis number cannot send texts',
          identifier: smsSenderNumberId(_tollFree),
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );

      final allowed = find.bySemanticsIdentifier(smsSenderNumberId(_local));
      expectTapTargetSemantics(tester, allowed, label: _local, identifier: smsSenderNumberId(_local));
      await tapViaSemantics(tester, allowed);
      await tester.pumpAndSettle();

      expect(picked, [_local]);

      handle.dispose();
    });

    testWidgets('without a restriction every number is offered as before', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpSheet(tester, blocked: const []);

      expect(find.text('This number cannot send texts'), findsNothing);
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(smsSenderNumberId(_tollFree)),
        label: _tollFree,
        identifier: smsSenderNumberId(_tollFree),
      );

      handle.dispose();
    });
  });

  group('the number a new SMS from a contact or a call goes from', () {
    const noTollFree = SmsSenderRules(smsTollFree: false);

    /// Opens [SmsSenderNumberSheet.pick] on a tap and records what it gives.
    Future<List<String?>> pumpPick(WidgetTester tester, {required List<String> numbers}) async {
      final picked = <String?>[];
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  picked.add(await SmsSenderNumberSheet.pick(context, numbers: numbers, rules: noTollFree)),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return picked;
    }

    testWidgets('is the only number, without asking, when it may send', (tester) async {
      final picked = await pumpPick(tester, numbers: const [_local]);

      expect(find.byType(SmsSenderNumberSheet), findsNothing);
      expect(picked, [_local]);
    });

    testWidgets('is none when the only number may not send: the sheet shows it disabled with why', (tester) async {
      final handle = tester.ensureSemantics();

      final picked = await pumpPick(tester, numbers: const [_tollFree]);

      expect(find.byType(SmsSenderNumberSheet), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(smsSenderNumberId(_tollFree))),
        isSemantics(
          label: '$_tollFree\nThis number cannot send texts',
          identifier: smsSenderNumberId(_tollFree),
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );

      // Closed without a pick: nothing to open.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(SmsSenderNumberSheet), findsNothing);
      expect(picked, [null]);

      handle.dispose();
    });

    testWidgets('is the one picked of several, the one that may not send offered disabled', (tester) async {
      final handle = tester.ensureSemantics();

      final picked = await pumpPick(tester, numbers: const [_tollFree, _local]);

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(smsSenderNumberId(_tollFree))),
        isSemantics(
          label: '$_tollFree\nThis number cannot send texts',
          identifier: smsSenderNumberId(_tollFree),
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
      final allowed = find.bySemanticsIdentifier(smsSenderNumberId(_local));
      expectTapTargetSemantics(tester, allowed, label: _local, identifier: smsSenderNumberId(_local));
      await tapViaSemantics(tester, allowed);
      await tester.pumpAndSettle();

      expect(picked, [_local]);

      handle.dispose();
    });

    testWidgets('takes an only toll-free number without asking where the core lets it send', (tester) async {
      final picked = <String?>[];
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked.add(
                await SmsSenderNumberSheet.pick(context, numbers: const [_tollFree], rules: SmsSenderRules.any),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(SmsSenderNumberSheet), findsNothing);
      expect(picked, [_tollFree]);
    });
  });
}
