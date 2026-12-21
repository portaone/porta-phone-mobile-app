import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';

import '../../helpers/screen_presets.dart';
import '../../helpers/semantics.dart';
import 'conversation_screen_harness.dart';

const _tollFree = '+18005550100';
const _peer = '+12025550101';
const _notice = 'Texts cannot be sent from your toll-free number.';

void main() {
  final created = DateTime(2026, 12, 15, 10);

  SmsMessage fromPeer(String content) => SmsMessage(
    id: 1,
    idKey: 's1',
    externalId: 'x1',
    conversationId: 7,
    fromPhoneNumber: _peer,
    toPhoneNumber: _tollFree,
    sendingStatus: SendingStatus.delivered,
    content: content,
    createdAt: created,
    updatedAt: created,
    deletedAt: null,
  );

  late MockSmsConversationCubit cubit;

  setUpAll(() => registerFallbackValue(DateTime(2000)));

  setUp(() {
    cubit = MockSmsConversationCubit();
    when(() => cubit.userReadedUntilUpdate(any())).thenAnswer((_) async {});
  });

  Future<List<String>> pump(WidgetTester tester, {required bool senderAllowed, List<SmsMessage> messages = const []}) {
    final state = SCSReady(
      (firstNumber: _tollFree, secondNumber: _peer, recipientId: null),
      messages: messages,
      historyEndReached: true,
    );
    return pumpCollectingOverflows(
      tester,
      ThemeProvider(
        settings: const ThemeSettings(),
        lightDynamic: null,
        darkDynamic: null,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Provider<AppTime>.value(
            value: AppTime(is24HourFormat: true),
            child: BlocProvider<SmsConversationCubit>.value(
              value: cubit,
              child: SmsConversationScreenWatch(
                state: state,
                userId: 'u1',
                userNumber: _tollFree,
                senderAllowed: senderAllowed,
                title: _peer,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('from a number that may send texts the thread offers Reply and no notice', (tester) async {
    final handle = tester.ensureSemantics();
    watchPresets.first.apply(tester);

    expect(await pump(tester, senderAllowed: true, messages: [fromPeer('Hi')]), isEmpty);

    expectTapTargetSemantics(
      tester,
      find.bySemanticsIdentifier(conversationWatchReplyId),
      label: 'Reply',
      identifier: conversationWatchReplyId,
    );
    expect(find.bySemanticsIdentifier(smsReadOnlyNoticeId), findsNothing);

    handle.dispose();
  });

  for (final preset in watchPresets) {
    testWidgets('on $preset a number that may not send texts gets no Reply; the notice says why', (tester) async {
      final handle = tester.ensureSemantics();
      preset.apply(tester);

      expect(await pump(tester, senderAllowed: false, messages: [fromPeer('Hi')]), isEmpty);

      expect(find.bySemanticsIdentifier(conversationWatchReplyId), findsNothing);
      expect(find.text('Hi'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(smsReadOnlyNoticeId)),
        isSemantics(label: _notice, identifier: smsReadOnlyNoticeId),
      );
      // Under the newest message, where Reply would be.
      expect(tester.getRect(find.text(_notice)).top, greaterThan(tester.getRect(find.text('Hi')).bottom));

      handle.dispose();
    });
  }

  testWidgets('an empty conversation from such a number says why under the empty state, without Reply', (tester) async {
    final handle = tester.ensureSemantics();
    watchPresets.first.apply(tester);

    expect(await pump(tester, senderAllowed: false), isEmpty);

    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.text(_notice), findsOneWidget);
    expect(find.bySemanticsIdentifier(conversationWatchReplyId), findsNothing);
    expect(find.bySemanticsIdentifier(smsReadOnlyNoticeId), findsOneWidget);

    handle.dispose();
  });
}
