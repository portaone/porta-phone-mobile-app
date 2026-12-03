import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';

import '../../helpers/screen_presets.dart';

void main() {
  final created = DateTime(2026, 11, 30, 12);

  ChatMessage sent(int id, String idKey, String content) => ChatMessage(
    id: id,
    idKey: idKey,
    senderId: 'me',
    chatId: 7,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: content,
    createdAt: created,
    updatedAt: created,
    editedAt: null,
    deletedAt: null,
  );

  const pending = ChatOutboxMessageEntry(idKey: 'k-pending', content: 'on its way', chatId: 7);
  final failed = const ChatOutboxMessageEntry(idKey: 'k-failed', content: 'not sent', chatId: 7).toFailed();

  final state = CVSReady(
    (chatId: 7, participantId: 'peer'),
    messages: [sent(1, 'm1', 'old text'), sent(2, 'm2', 'to delete'), sent(3, 'm3', 'plain')],
    outboxMessages: [pending, failed],
    outboxMessageEdits: [
      const ChatOutboxMessageEditEntry(id: 1, idKey: 'm1', chatId: 7, newContent: 'new text').toFailed(),
    ],
    outboxMessageDeletes: [const ChatOutboxMessageDeleteEntry(id: 2, idKey: 'm2', chatId: 7).toFailed()],
  );

  Widget app(Widget Function(BuildContext context) builder) => ThemeProvider(
    settings: const ThemeSettings(),
    lightDynamic: null,
    darkDynamic: null,
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Provider<AppTime>.value(
        value: AppTime(is24HourFormat: true),
        child: Scaffold(body: Builder(builder: builder)),
      ),
    ),
  );

  Future<Map<String, ConversationWatchMessage>> messages(WidgetTester tester) async {
    late List<ConversationWatchMessage> result;
    await tester.pumpWidget(
      app((context) {
        result = ConversationWatchChat.messagesOf(context, state, 'me');
        return const SizedBox();
      }),
    );
    return {for (final message in result) message.key: message};
  }

  testWidgets('a message the outbox gave up on says it was not sent and is not drawn as on its way', (tester) async {
    final byKey = await messages(tester);

    expect(byKey['k-failed']!.note, 'Not sent');
    expect(byKey['k-failed']!.mark, isNull);
    expect(byKey['k-pending']!.note, isNull);
    expect(byKey['k-pending']!.mark, ConversationWatchMark.pending);
  });

  testWidgets('a failed message stays at the time it was sent, with that time', (tester) async {
    ChatMessage from(String idKey, String senderId, DateTime at) => ChatMessage(
      id: at.hour,
      idKey: idKey,
      senderId: senderId,
      chatId: 7,
      replyToId: null,
      forwardFromId: null,
      authorId: null,
      content: idKey,
      createdAt: at,
      updatedAt: at,
      editedAt: null,
      deletedAt: null,
    );
    final sentAt = DateTime(2026, 11, 30, 10);
    late List<ConversationWatchMessage> result;
    await tester.pumpWidget(
      app((context) {
        result = ConversationWatchChat.messagesOf(
          context,
          CVSReady(
            (chatId: 7, participantId: 'peer'),
            messages: [
              from('reply', 'peer', DateTime(2026, 11, 30, 12)),
              from('question', 'peer', DateTime(2026, 11, 30, 9)),
            ],
            outboxMessages: [
              pending,
              const ChatOutboxMessageEntry(
                idKey: 'k-failed',
                content: 'not sent',
                chatId: 7,
              ).copyWith(createdAt: sentAt).toFailed(),
            ],
          ),
          'me',
        );
        return const SizedBox();
      }),
    );

    expect([for (final message in result) message.key], ['k-pending', 'reply', 'k-failed', 'question']);
    expect(result[2].time, sentAt);
    expect(result[0].time, isNull);
  });

  testWidgets('a failed edit or delete says so under its message', (tester) async {
    final byKey = await messages(tester);

    expect(byKey['m1']!.text, 'new text');
    expect(byKey['m1']!.note, 'Edit not saved');
    expect(byKey['m2']!.text, 'to delete');
    expect(byKey['m2']!.note, 'Not deleted');
    expect(byKey['m3']!.note, isNull);
    expect(byKey['m3']!.mark, ConversationWatchMark.sent);
  });

  testWidgets('a failed edit of a message deleted since says nothing', (tester) async {
    final deleted = ChatMessage(
      id: 4,
      idKey: 'm4',
      senderId: 'me',
      chatId: 7,
      replyToId: null,
      forwardFromId: null,
      authorId: null,
      content: '-',
      createdAt: created,
      updatedAt: created,
      editedAt: null,
      deletedAt: created,
    );
    late List<ConversationWatchMessage> result;
    await tester.pumpWidget(
      app((context) {
        result = ConversationWatchChat.messagesOf(
          context,
          CVSReady(
            (chatId: 7, participantId: 'peer'),
            messages: [deleted],
            outboxMessageEdits: [
              const ChatOutboxMessageEditEntry(id: 4, idKey: 'm4', chatId: 7, newContent: 'new text').toFailed(),
            ],
          ),
          'me',
        );
        return const SizedBox();
      }),
    );

    expect(result.single.text, '[deleted]');
    expect(result.single.note, isNull);
  });

  for (final preset in watchPresets) {
    testWidgets('on $preset the failed message shows its note and no clock', (tester) async {
      preset.apply(tester);
      await tester.pumpWidget(
        app(
          (context) => ConversationWatchThread(
            title: 'Peer',
            messages: ConversationWatchChat.messagesOf(
              context,
              CVSReady(state.credentials, outboxMessages: [failed]),
              'me',
            ),
            onSend: (_) {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Not sent'), findsOneWidget);
      expect(find.byIcon(Icons.schedule), findsNothing);
    });
  }
}
