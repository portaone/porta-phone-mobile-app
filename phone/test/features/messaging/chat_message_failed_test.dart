import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/chat_message_view.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../helpers/helpers.dart';

void main() {
  final created = DateTime(2026, 9, 1, 12);

  final sent = ChatMessage(
    id: 501,
    idKey: 'sent-1',
    senderId: 'me',
    chatId: 7,
    replyToId: null,
    forwardFromId: null,
    authorId: null,
    content: 'original text',
    createdAt: created,
    updatedAt: created,
    editedAt: null,
    deletedAt: null,
  );

  late List<String> calls;

  setUp(() => calls = []);

  Widget app({
    ChatMessage? message,
    ChatOutboxMessageEntry? outboxMessage,
    ChatOutboxMessageEditEntry? edit,
    ChatOutboxMessageDeleteEntry? delete,
  }) => MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ListView(
        children: [
          ChatMessageView(
            timeFormat: DateFormat('HH:mm'),
            userId: 'me',
            message: message,
            outboxMessage: outboxMessage,
            outboxEditEntry: edit,
            outboxDeleteEntry: delete,
            handleSetForReply: (_) {},
            handleSetForForward: (_) {},
            handleSetForEdit: (_) {},
            handleDelete: (_) {},
            handleRetryFailed: (failure) => calls.add('retry $failure'),
            handleDiscardFailed: (failure) => calls.add('discard $failure'),
            handleChangeUnsent: (entry) => calls.add('change ${entry.idKey}'),
          ),
        ],
      ),
    ),
  );

  /// Opens a bubble's menu: the bubble first puts the keyboard away and waits
  /// for it, which is a timer rather than a frame, so settling alone would
  /// return before the menu is up.
  Future<void> open(WidgetTester tester, Finder bubble, {bool longPress = false}) async {
    longPress ? await tester.longPress(bubble) : await tester.tap(bubble);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  const pending = ChatOutboxMessageEntry(idKey: 'k1', content: 'hello', chatId: 7);
  final failed = pending.incAttempt().toFailed();

  testWidgets('a message still being sent shows the spinner and offers no retry', (tester) async {
    await tester.pumpWidget(app(outboxMessage: pending));

    expect(find.text('Not sent'), findsNothing);
    await open(tester, find.text('hello'), longPress: true);
    expect(find.text('Copy to clipboard'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a failed message says it was not sent and a tap offers Retry and Delete', (tester) async {
    await tester.pumpWidget(app(outboxMessage: failed));

    expect(find.text('Not sent'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    await open(tester, find.text('hello'));
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, ['retry ${ChatOutboxMessageFailure(failed)}']);
  });

  testWidgets('a failed message says the time it was sent; one on its way says none yet', (tester) async {
    final sentAt = DateTime(2026, 9, 1, 9, 41);
    await tester.pumpWidget(app(outboxMessage: failed.copyWith(createdAt: sentAt)));
    expect(find.text('09:41'), findsOneWidget);

    await tester.pumpWidget(app(outboxMessage: pending.copyWith(createdAt: sentAt)));
    expect(find.text('09:41'), findsNothing);
  });

  testWidgets('Delete on a failed message discards it', (tester) async {
    await tester.pumpWidget(app(outboxMessage: failed));

    await open(tester, find.text('hello'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(calls, ['discard ${ChatOutboxMessageFailure(failed)}']);
  });

  testWidgets('Copy on a message that was never sent copies its text', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(app(outboxMessage: failed));

    await open(tester, find.text('hello'));
    await tester.tap(find.text('Copy to clipboard'));
    await tester.pumpAndSettle();

    expect(copied, 'hello');
  });

  testWidgets('a failed edit shows the new text, says the edit was not saved and offers Discard', (tester) async {
    final edit = const ChatOutboxMessageEditEntry(
      id: 501,
      idKey: 'sent-1',
      chatId: 7,
      newContent: 'new text',
    ).incAttempts().toFailed();
    await tester.pumpWidget(app(message: sent, edit: edit));

    expect(find.text('new text'), findsOneWidget);
    expect(find.text('Edit not saved'), findsOneWidget);

    await open(tester, find.text('new text'));
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(calls, ['discard ${ChatOutboxEditFailure(edit)}']);
  });

  testWidgets('a failed delete keeps the text, says the message was not deleted and offers Retry', (tester) async {
    final delete = const ChatOutboxMessageDeleteEntry(id: 501, idKey: 'sent-1', chatId: 7).incAttempts().toFailed();
    await tester.pumpWidget(app(message: sent, delete: delete));

    expect(find.text('original text'), findsOneWidget);
    expect(find.text('[deleted]'), findsNothing);
    expect(find.text('Not deleted'), findsOneWidget);

    await open(tester, find.text('Not deleted'));
    expect(find.text('Delete'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(calls, ['retry ${ChatOutboxDeleteFailure(delete)}']);
  });

  testWidgets('a failed edit of a message deleted since is not offered again', (tester) async {
    final edit = const ChatOutboxMessageEditEntry(
      id: 501,
      idKey: 'sent-1',
      chatId: 7,
      newContent: 'new text',
    ).incAttempts().toFailed();
    final deleted = ChatMessage(
      id: 501,
      idKey: 'sent-1',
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
    await tester.pumpWidget(app(message: deleted, edit: edit));

    expect(find.text('[deleted]'), findsOneWidget);
    expect(find.text('Edit not saved'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a sent message with nothing failed opens no menu on a tap', (tester) async {
    await tester.pumpWidget(app(message: sent));

    await open(tester, find.text('original text'));

    expect(find.text('Copy to clipboard'), findsNothing);
  });

  testWidgets('a failed message of the user\'s own goes back to be changed; one passed on does not', (tester) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(app(outboxMessage: failed));
    await open(tester, find.text('hello'));
    await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuEditId));
    await tester.pumpAndSettle();
    expect(calls, ['change k1']);

    final passedOn = const ChatOutboxMessageEntry(
      idKey: 'k2',
      content: 'hello',
      chatId: 7,
      forwardFromId: 3,
      authorId: 'peer',
    ).incAttempt().toFailed('attachment_not_found');
    await tester.pumpWidget(app(outboxMessage: passedOn));
    await tester.pump();
    // Why it was not sent is said, and sending it again would only repeat it.
    expect(find.text('The attachment is no longer available'), findsOneWidget);
    await open(tester, find.text('Not sent'));
    expect(find.bySemanticsIdentifier(chatMessageMenuEditId), findsNothing);
    expect(find.bySemanticsIdentifier(chatMessageMenuRetryId), findsNothing);
    expect(find.bySemanticsIdentifier(chatMessageMenuDiscardId), findsOneWidget);

    handle.dispose();
  });

  group('the ids a flow on the device reads', () {
    testWidgets('each state of a message of the user\'s is a node of the bubble by its id', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(app(outboxMessage: pending));
      await tester.pump();
      expect(find.bySemanticsIdentifier(chatMessageStatePendingId), findsOneWidget);
      expect(find.bySemanticsIdentifier(chatMessageStateFailedId), findsNothing);

      await tester.pumpWidget(app(outboxMessage: failed));
      await tester.pump();
      expect(find.bySemanticsIdentifier(chatMessageStateFailedId), findsOneWidget);
      expect(find.bySemanticsIdentifier(chatMessageStatePendingId), findsNothing);

      await tester.pumpWidget(app(message: sent));
      await tester.pump();
      expect(find.bySemanticsIdentifier(chatMessageStateSentId), findsOneWidget);

      handle.dispose();
    });

    testWidgets('Retry and Discard of a failed message are pressed by their ids', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(app(outboxMessage: failed));
      await open(tester, find.text('hello'));

      for (final id in [chatMessageMenuCopyId, chatMessageMenuRetryId, chatMessageMenuDiscardId]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      expect(find.bySemanticsIdentifier(chatMessageMenuDeleteId), findsNothing);
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuRetryId));
      await tester.pumpAndSettle();
      expect(calls, ['retry ${ChatOutboxMessageFailure(failed)}']);

      await open(tester, find.text('hello'));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(chatMessageMenuDiscardId));
      await tester.pumpAndSettle();
      expect(calls.last, 'discard ${ChatOutboxMessageFailure(failed)}');

      handle.dispose();
    });

    testWidgets('the menu of a sent message names each entry by its id', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(app(message: sent));
      await open(tester, find.text('original text'), longPress: true);

      for (final id in [
        chatMessageMenuCopyId,
        chatMessageMenuReplyId,
        chatMessageMenuForwardId,
        chatMessageMenuEditId,
        chatMessageMenuDeleteId,
      ]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      expect(find.bySemanticsIdentifier(chatMessageMenuRetryId), findsNothing);

      handle.dispose();
    });
  });
}
