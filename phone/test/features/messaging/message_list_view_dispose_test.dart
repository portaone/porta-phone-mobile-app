import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import 'conversation_screen_harness.dart';

class _MockChatTypingCubit extends MockCubit<TypingUsers> implements ChatTypingCubit {}

class _MockSmsTypingCubit extends MockCubit<TypingNumbers> implements SmsTypingCubit {}

void main() {
  final views = <(String, Widget)>[
    (
      'a chat',
      ChatMessageListView(
        userId: 'me',
        isGroup: false,
        messages: const [],
        fetchingHistory: false,
        outboxMessages: const [],
        outboxMessageEdits: const [],
        outboxMessageDeletes: const [],
        readCursors: const [],
        historyEndReached: true,
        onSendMessage: (_, _) {},
        onSendReply: (_, _, _) {},
        onSendForward: (_, _) {},
        onSendEdit: (_, _) {},
        onDelete: (_) {},
        onRetryFailed: (_) {},
        onDiscardFailed: (_) {},
        userReadedUntilUpdate: (_) {},
        onFetchHistory: () async {},
      ),
    ),
    (
      'an SMS conversation',
      SmsMessageListView(
        userId: 'me',
        userNumber: '+12025550101',
        senderAllowed: true,
        messages: const [],
        fetchingHistory: false,
        outboxMessages: const [],
        outboxMessageDeletes: const [],
        readCursors: const [],
        historyEndReached: true,
        onSendMessage: (_, _) {},
        onDelete: (_) {},
        onRetryFailed: (_) {},
        onDiscardFailed: (_) {},
        userReadedUntilUpdate: (_) {},
        onFetchHistory: () async {},
      ),
    ),
  ];

  for (final (kind, view) in views) {
    testWidgets('the view of $kind lets its text and scroll controllers go when it goes', (tester) async {
      // The bar of the connection state over the list reads the messaging bloc.
      final messaging = ConversationScreenHarness().messagingBloc;
      final chatTyping = _MockChatTypingCubit();
      final smsTyping = _MockSmsTypingCubit();
      whenListen(chatTyping, const Stream<TypingUsers>.empty(), initialState: const <String>{});
      whenListen(smsTyping, const Stream<TypingNumbers>.empty(), initialState: const <String>{});

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RepositoryProvider<AppTime>.value(
            value: AppTime(is24HourFormat: true),
            child: MultiBlocProvider(
              providers: [
                BlocProvider<MessagingBloc>.value(value: messaging),
                BlocProvider<ChatsForwardingCubit>(create: (_) => ChatsForwardingCubit()),
                BlocProvider<ChatTypingCubit>.value(value: chatTyping),
                BlocProvider<SmsTypingCubit>.value(value: smsTyping),
              ],
              child: Scaffold(body: view),
            ),
          ),
        ),
      );
      final text = tester.widget<TextField>(find.byType(TextField)).controller!;
      final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;

      await tester.pumpWidget(const SizedBox());

      // A disposed notifier refuses a listener; one left alive takes it.
      expect(() => text.addListener(() {}), throwsFlutterError);
      expect(() => scroll.addListener(() {}), throwsFlutterError);
    });
  }
}
