import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../helpers/helpers.dart';
import 'conversation_screen_harness.dart';

class _MockSmsBuilder extends MockCubit<SmsCBState> implements SmsConversationBuilderCubit {}

void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  Future<void> pumpInfo(WidgetTester tester, {NotificationMute? mute, VoidCallback? onDelete}) async {
    await tester.pumpWidget(
      wrap(
        GroupMmsInfoView(
          otherNumbers: const ['+12125550101', '+13105550102'],
          userNumber: '+19404060052',
          timeFormat: DateFormat.Hm(),
          dateFormat: DateFormat.MMMd(),
          mute: mute,
          onMuteChoice: mute == null ? null : (_) {},
          onDelete: onDelete ?? () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the group info', () {
    testWidgets('is anchored, and deletes for the user once confirmed', (tester) async {
      final handle = tester.ensureSemantics();
      var deleted = 0;

      await pumpInfo(tester, onDelete: () => deleted++);

      expect(find.bySemanticsIdentifier(groupMmsInfoScreenId), findsOneWidget);
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(groupMmsInfoDeleteId),
        label: 'Delete for me',
        identifier: groupMmsInfoDeleteId,
      );

      await tapViaSemantics(tester, find.bySemanticsIdentifier(groupMmsInfoDeleteId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(confirmDialogYesButtonId));
      await tester.pumpAndSettle();

      expect(deleted, 1);

      handle.dispose();
    });

    testWidgets('says that some participants reply one-to-one', (tester) async {
      await pumpInfo(tester);

      expect(find.textContaining('reply to you one-to-one'), findsOneWidget);
    });

    testWidgets('offers the notifications row only where the core takes a mute', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpInfo(tester);
      expect(find.bySemanticsIdentifier(chatInfoNotificationsId), findsNothing);

      await pumpInfo(tester, mute: NotificationMute.none);
      expect(find.bySemanticsIdentifier(chatInfoNotificationsId), findsOneWidget);

      handle.dispose();
    });

    testWidgets('nothing on it is left unnamed', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpInfo(tester, mute: NotificationMute.none);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      handle.dispose();
    });
  });

  testWidgets('a group too big to reply to says so where the field would be', (tester) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(
      wrap(
        const ConversationReadOnlyNotice(
          text: 'This group is too big to reply to.',
          identifier: groupMmsReadOnlyNoticeId,
        ),
      ),
    );

    expect(find.bySemanticsIdentifier(groupMmsReadOnlyNoticeId), findsOneWidget);
    expect(find.bySemanticsLabel('This group is too big to reply to.'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('a recipient of a new message is one stop that takes it back', (tester) async {
    final handle = tester.ensureSemantics();
    final removed = <String>[];

    await tester.pumpWidget(
      wrap(SmsRecipientsChips(recipients: const ['+12125550101'], maxRecipients: 10, onRemove: removed.add)),
    );

    final chip = find.bySemanticsIdentifier(smsBuilderRecipientId('+12125550101'));
    expect(chip, findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Remove \+12125550101')), findsOneWidget);
    await tapViaSemantics(tester, chip);

    expect(removed, ['+12125550101']);
    expect(find.text('1 of 10 recipients'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('the info button of a group is a named button with its id', (tester) async {
    final handle = tester.ensureSemantics();
    var opened = 0;

    await tester.pumpWidget(wrap(GroupMmsInfoButton(onPressed: () => opened++)));

    expectTapTargetSemantics(
      tester,
      find.bySemanticsIdentifier(groupMmsInfoOpenId),
      label: 'Group info',
      identifier: groupMmsInfoOpenId,
    );
    await tapViaSemantics(tester, find.bySemanticsIdentifier(groupMmsInfoOpenId));
    expect(opened, 1);

    handle.dispose();
  });

  group('the bottom of a group conversation', () {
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
      String? userNumber,
      bool readOnly = false,
      bool senderAllowed = true,
      List<GroupMmsOutboxMessageEntry> outboxMessages = const [],
    }) async {
      await tester.pumpWidget(
        RepositoryProvider<AppTime>.value(
          value: AppTime(is24HourFormat: true),
          child: BlocProvider<MessagingBloc>.value(
            value: messagingBloc,
            child: wrap(
              GroupMmsMessageListView(
                tenantId: '',
                userId: 'u1',
                userNumbers: const ['+19404060052'],
                userNumber: userNumber,
                readOnly: readOnly,
                senderAllowed: senderAllowed,
                messages: const [],
                outboxMessages: outboxMessages,
                readCursors: const [],
                fetchingHistory: false,
                historyEndReached: true,
                onSendMessage: (content, fromNumber, files) async => true,
                userReadUntilUpdate: (_) {},
                onFetchHistory: () async {},
                onRetry: (_) {},
                onDiscard: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('is the message field for a member of a group that takes replies', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpList(tester, userNumber: '+19404060052');

      expect(find.bySemanticsIdentifier(messageInputId), findsOneWidget);
      expect(find.bySemanticsIdentifier(groupMmsReadOnlyNoticeId), findsNothing);

      handle.dispose();
    });

    testWidgets('says why instead where no reply can go', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpList(tester, userNumber: '+19404060052', readOnly: true);
      expect(find.bySemanticsIdentifier(messageInputId), findsNothing);
      expect(find.text('This group is too big to reply to.'), findsOneWidget);

      await pumpList(tester);
      expect(find.bySemanticsIdentifier(messageInputId), findsNothing);
      expect(find.text('You are not in this group any more'), findsOneWidget);

      await pumpList(tester, userNumber: '+18005550100', senderAllowed: false);
      expect(find.bySemanticsIdentifier(messageInputId), findsNothing);
      expect(find.bySemanticsIdentifier(groupMmsReadOnlyNoticeId), findsOneWidget);
      expect(find.text('Group messages cannot be sent from your toll-free number.'), findsOneWidget);

      handle.dispose();
    });

    testWidgets('offers a message that was not sent Delete and no Retry where the number may not send', (tester) async {
      final handle = tester.ensureSemantics();
      final failed = GroupMmsOutboxMessageEntry(
        idKey: 'k1',
        fromPhoneNumber: '+18005550100',
        toPhoneNumbers: const ['+12125550101', '+13105550102'],
        content: 'hello all',
        conversationId: 3,
        state: ChatOutboxState.failed,
        failureCode: 'group_mms_toll_free',
        createdAt: DateTime(2026, 9, 1, 9, 41),
      );

      Future<void> openMenu() async {
        await tester.tap(find.text('hello all'));
        // The bubble puts the keyboard away first and waits for it on a timer.
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
      }

      await pumpList(tester, userNumber: '+18005550100', senderAllowed: false, outboxMessages: [failed]);
      await openMenu();
      expect(find.bySemanticsIdentifier(chatMessageMenuDiscardId), findsOneWidget);
      expect(find.bySemanticsIdentifier(chatMessageMenuRetryId), findsNothing);

      // Where the number may send, the same message is offered again.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await pumpList(tester, userNumber: '+18005550100', outboxMessages: [failed]);
      await openMenu();
      expect(find.bySemanticsIdentifier(chatMessageMenuRetryId), findsOneWidget);

      handle.dispose();
    });
  });

  group('Create group of a new SMS', () {
    late _MockSmsBuilder builder;

    setUp(() {
      builder = _MockSmsBuilder();
      when(() => builder.groupsEnabled).thenReturn(true);
      when(() => builder.maxRecipients).thenReturn(10);
    });

    Future<void> pumpBuilder(WidgetTester tester, {required bool groupStartBlocked}) async {
      whenListen(
        builder,
        const Stream<SmsCBState>.empty(),
        initialState: SmsCBCommon(const [], groupStartBlocked: groupStartBlocked),
      );
      await tester.pumpWidget(
        wrap(
          BlocProvider<SmsConversationBuilderCubit>.value(value: builder, child: const SmsConversationBuilderView()),
        ),
      );
      await tester.pump();
    }

    testWidgets('is disabled with why when no number of the user\'s may start a group', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpBuilder(tester, groupStartBlocked: true);

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(smsBuilderCreateGroupId)),
        isSemantics(
          label: 'Create group\nGroup messages cannot be sent from toll-free numbers',
          identifier: smsBuilderCreateGroupId,
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );

      handle.dispose();
    });

    testWidgets('starts a group otherwise', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpBuilder(tester, groupStartBlocked: false);

      final create = find.bySemanticsIdentifier(smsBuilderCreateGroupId);
      expectTapTargetSemantics(tester, create, label: 'Create group', identifier: smsBuilderCreateGroupId);
      await tapViaSemantics(tester, create);
      verify(() => builder.onCreateGroupChosen()).called(1);

      handle.dispose();
    });
  });

  testWidgets('Next of a new group SMS is a named button with its id', (tester) async {
    final handle = tester.ensureSemantics();
    var next = 0;

    await tester.pumpWidget(wrap(SmsBuilderGroupActions(canGoOn: true, onNext: () => next++)));

    final button = find.bySemanticsIdentifier(smsBuilderNextId);
    expectTapTargetSemantics(tester, button, label: 'Next', identifier: smsBuilderNextId);
    await tapViaSemantics(tester, button);
    expect(next, 1);

    handle.dispose();
  });

  group('the button under the number field of a new SMS', () {
    Future<List<String>> pumpAction(WidgetTester tester, {required bool groupMode, bool groupFull = false}) async {
      final calls = <String>[];
      await tester.pumpWidget(
        wrap(
          SmsBuilderTypedNumberAction(
            number: '+12125550101',
            groupMode: groupMode,
            groupFull: groupFull,
            onPressed: () => calls.add('pressed'),
          ),
        ),
      );
      return calls;
    }

    testWidgets('in a group it adds the typed number', (tester) async {
      final handle = tester.ensureSemantics();

      final calls = await pumpAction(tester, groupMode: true);

      final add = find.bySemanticsIdentifier(smsBuilderAddRecipientId);
      expectTapTargetSemantics(tester, add, label: 'Add +12125550101', identifier: smsBuilderAddRecipientId);
      await tapViaSemantics(tester, add);
      expect(calls, ['pressed']);

      handle.dispose();
    });

    testWidgets('without a group it writes to the typed number', (tester) async {
      final handle = tester.ensureSemantics();

      final calls = await pumpAction(tester, groupMode: false);

      final write = find.bySemanticsIdentifier(smsBuilderWriteToNumberId);
      expectTapTargetSemantics(tester, write, label: 'Write to +12125550101', identifier: smsBuilderWriteToNumberId);
      await tapViaSemantics(tester, write);
      expect(calls, ['pressed']);

      handle.dispose();
    });

    testWidgets('in a full group it only says so', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpAction(tester, groupMode: true, groupFull: true);

      expect(find.bySemanticsIdentifier(smsBuilderAddRecipientId), findsNothing);
      expect(find.text('The group is full'), findsOneWidget);

      handle.dispose();
    });
  });
}
