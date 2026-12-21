import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../helpers/helpers.dart';
import 'attachments_fixtures.dart';
import 'conversation_screen_harness.dart';

class _MockConversationMediaCubit extends MockCubit<ConversationMediaState> implements ConversationMediaCubit {}

class _MockPhoenixChannel extends Mock implements PhoenixChannel {}

class _MockPush extends Mock implements Push {}

/// Stands for the other apps of the device: it notes what was opened.
class _FakeActions implements AttachmentActions {
  final opened = <String>[];

  @override
  Future<bool> open(File file, MessageAttachment attachment) async {
    opened.add(attachment.id);
    return true;
  }

  @override
  Future<void> share(File file, MessageAttachment attachment) async {}

  @override
  Future<void> shareAll(List<(File, MessageAttachment)> files) async {}

  @override
  Future<void> shareReady(List<MessageAttachment> attachments, Future<File> Function(String id) fetch) async {}

  @override
  Future<bool> saveToGallery(File file, MessageAttachment attachment) async => true;
}

ConversationAttachment _item(String id, {String kind = 'image', String? fileName}) => ConversationAttachment(
  messageId: 1,
  createdAt: DateTime.utc(2026, 12, 17, 9, 41),
  attachment: MessageAttachment(
    id: id,
    position: 0,
    kindName: kind,
    statusName: 'ready',
    fileName: fileName,
    size: 2048,
    thumbnailContentType: kind == 'image' ? 'image/jpeg' : null,
  ),
);

void main() {
  setUpAll(() => registerFallbackValue(ConversationAttachmentsTab.media));

  late Directory root;
  late AttachmentsRepository cache;
  late _FakeActions actions;
  late _MockConversationMediaCubit cubit;

  setUp(() {
    root = Directory.systemTemp.createTempSync('conversation_media_semantics_test_');
    cache = attachmentsRepositoryAt('${root.path}/cache');
    // The thumbnails of the pictures are on the device already: a tile asks
    // for nothing.
    for (final name in ['p1.thumb', 'p2.thumb', 'p1', 'p2']) {
      File('${root.path}/cache/$name')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
    }
    actions = _FakeActions();
    cubit = _MockConversationMediaCubit();
    when(() => cubit.retry(any())).thenAnswer((_) async {});
    when(() => cubit.fetchMore(any())).thenAnswer((_) async {});
    // Its tiles tell what is on screen by the kind of the conversation.
    when(() => cubit.kind).thenReturn(ConversationKind.chat);
  });

  tearDown(() {
    cache.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Widget wrap(Widget child) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<AttachmentsRepository>.value(value: cache),
      RepositoryProvider<AttachmentActions>.value(value: actions),
      RepositoryProvider<AppTime>.value(value: AppTime(is24HourFormat: true)),
    ],
    child: MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BlocProvider<ConversationMediaCubit>.value(value: cubit, child: child),
    ),
  );

  void showing(ConversationMediaState state) => when(() => cubit.state).thenReturn(state);

  group('the media screen', () {
    testWidgets('the tabs are named tap targets; Files shows the files as rows that open them', (tester) async {
      final handle = tester.ensureSemantics();
      showing(
        ConversationMediaState(
          media: ConversationMediaTabState(
            status: ConversationMediaStatus.ready,
            items: [_item('p1')],
            endReached: true,
          ),
          files: ConversationMediaTabState(
            status: ConversationMediaStatus.ready,
            items: [_item('f1', kind: 'document', fileName: 'report.pdf')],
            endReached: true,
          ),
        ),
      );

      await tester.pumpWidget(wrap(const ConversationMediaScreen()));
      await tester.pump();

      expect(find.bySemanticsIdentifier(conversationMediaScreenId), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(conversationMediaTabMediaId)),
        isSemantics(label: 'Tab 1 of 2\nMedia', identifier: conversationMediaTabMediaId, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentTileId)),
        isSemantics(label: 'Photo', identifier: messageAttachmentTileId, isButton: true, hasTapAction: true),
      );

      await tapViaSemantics(tester, find.bySemanticsIdentifier(conversationMediaTabFilesId));
      await tester.pumpAndSettle();

      final row = find.bySemanticsIdentifier(messageAttachmentRowId);
      expect(row, findsOneWidget);
      expect(
        tester.getSemantics(row),
        isSemantics(label: 'Open report.pdf', identifier: messageAttachmentRowId, isButton: true, hasTapAction: true),
      );
      // As in a bubble: a tap opens the file, here already on the device.
      File('${root.path}/cache/f1')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      await tester.runAsync(() => tapViaSemantics(tester, row));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(actions.opened, ['f1']);
      // Its month stands over it as a heading, the day and the time of its message beside it.
      final at = DateTime.utc(2026, 12, 17, 9, 41).toLocal();
      expect(find.text(DateFormat.yMMMM('en').format(at)), findsOne);
      expect(find.text(DateFormat('d MMM', 'en').format(at)), findsOne);
      expect(find.text(DateFormat.Hm('en').format(at)), findsOne);

      handle.dispose();
    });

    testWidgets('a tile opens the viewer on its picture', (tester) async {
      final handle = tester.ensureSemantics();
      showing(
        ConversationMediaState(
          media: ConversationMediaTabState(
            status: ConversationMediaStatus.ready,
            items: [_item('p1'), _item('p2')],
            endReached: true,
          ),
        ),
      );

      await tester.pumpWidget(wrap(const ConversationMediaScreen()));
      await tester.pump();

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentTileId).last);
      await tester.pump();

      final viewer = tester.widget<AttachmentViewer>(find.byType(AttachmentViewer));
      expect(viewer.attachments.map((a) => a.id), ['p1', 'p2']);
      expect(viewer.initialIndex, 1);

      handle.dispose();
    });

    testWidgets('a tab that could not be loaded says so and offers a retry', (tester) async {
      final handle = tester.ensureSemantics();
      showing(const ConversationMediaState(media: ConversationMediaTabState(status: ConversationMediaStatus.error)));

      await tester.pumpWidget(wrap(const ConversationMediaScreen()));
      await tester.pump();

      expect(find.text('Could not load the attachments. Check the connection and try again.'), findsOneWidget);
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(conversationMediaRetryId),
        label: 'Retry',
        identifier: conversationMediaRetryId,
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(conversationMediaRetryId));
      verify(() => cubit.retry(ConversationAttachmentsTab.media)).called(1);

      handle.dispose();
    });

    testWidgets('a next page that failed keeps the list and offers a retry at its end', (tester) async {
      final handle = tester.ensureSemantics();
      showing(
        ConversationMediaState(
          media: ConversationMediaTabState(
            status: ConversationMediaStatus.ready,
            items: [_item('p1')],
            moreFailed: true,
          ),
        ),
      );

      await tester.pumpWidget(wrap(const ConversationMediaScreen()));
      await tester.pump();

      expect(find.bySemanticsIdentifier(messageAttachmentTileId), findsOneWidget);
      expect(find.text('Could not load more'), findsOneWidget);
      await tapViaSemantics(tester, find.bySemanticsIdentifier(conversationMediaRetryId));
      verify(() => cubit.retry(ConversationAttachmentsTab.media)).called(1);

      handle.dispose();
    });

    testWidgets('a next page that fails is asked for once, and again only at Retry', (tester) async {
      final handle = tester.ensureSemantics();
      // The real cubit under the real view: the failure of a page builds the
      // view again with the list still at its end, and that must not ask.
      final socket = MockPhoenixSocket();
      final channel = _MockPhoenixChannel();
      when(() => channel.state).thenReturn(PhoenixChannelState.joined);
      when(() => channel.topic).thenReturn('chat:42');
      when(() => socket.channels).thenReturn({'chat:42': channel});
      var failing = true;
      var nextPagesAsked = 0;
      when(() => channel.push(any(), any())).thenAnswer((invocation) {
        final payload = invocation.positionalArguments[1] as Map<String, dynamic>;
        final pictures = (payload['kinds'] as List).first == 'image';
        final first = payload['created_before'] == null;
        final push = _MockPush();
        if (pictures && !first) {
          nextPagesAsked++;
          if (failing) {
            when(() => push.future).thenAnswer((_) async => throw StateError('no connection'));
            return push;
          }
        }
        final items = pictures && first
            ? [
                {
                  'message_id': 9,
                  'created_at': DateTime.utc(2026, 12, 17, 9, 41).toIso8601String(),
                  'attachment': {'id': 'p1', 'kind': 'image', 'status': 'ready', 'position': 0},
                },
              ]
            : const <Map<String, dynamic>>[];
        when(() => push.future).thenAnswer((_) async => PushResponse(status: 'ok', response: {'data': items}));
        return push;
      });
      // A page of one: the first page is full, so more may lie behind it.
      final real = ConversationMediaCubit(socket, kind: ConversationKind.chat, conversationId: 42, pageSize: 1);
      addTearDown(real.close);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<AttachmentsRepository>.value(value: cache),
            RepositoryProvider<AttachmentActions>.value(value: actions),
            RepositoryProvider<AppTime>.value(value: AppTime(is24HourFormat: true)),
          ],
          child: MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BlocProvider<ConversationMediaCubit>.value(value: real, child: const ConversationMediaScreen()),
          ),
        ),
      );
      // Many frames: each one after the failure is a chance to ask again.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(real.state.media.moreFailed, isTrue);
      expect(nextPagesAsked, 1);
      expect(find.text('Could not load more'), findsOneWidget);

      failing = false;
      await tapViaSemantics(tester, find.bySemanticsIdentifier(conversationMediaRetryId));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(nextPagesAsked, 2);
      expect((real.state.media.moreFailed, real.state.media.endReached), (false, true));

      handle.dispose();
    });

    testWidgets('an empty tab says there is nothing, which is not an error', (tester) async {
      showing(const ConversationMediaState(media: ConversationMediaTabState(status: ConversationMediaStatus.ready)));

      await tester.pumpWidget(wrap(const ConversationMediaScreen()));
      await tester.pump();

      expect(find.text('No photos or videos in this conversation yet'), findsOneWidget);
      expect(find.bySemanticsIdentifier(conversationMediaRetryId), findsNothing);
    });
  });

  group('the entry', () {
    Widget info({VoidCallback? onOpenMedia}) => MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: GroupMmsInfoView(
        otherNumbers: const ['+12025550102'],
        userNumber: '+12025550101',
        timeFormat: DateFormat('HH:mm'),
        dateFormat: DateFormat('d MMM'),
        onDelete: () {},
        onOpenMedia: onOpenMedia,
      ),
    );

    testWidgets('is a named row of the info that opens the media', (tester) async {
      final handle = tester.ensureSemantics();
      var opened = 0;

      await tester.pumpWidget(info(onOpenMedia: () => opened++));

      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(conversationMediaOpenId),
        label: 'Media and files',
        identifier: conversationMediaOpenId,
      );
      await tapViaSemantics(tester, find.bySemanticsIdentifier(conversationMediaOpenId));
      expect(opened, 1);

      handle.dispose();
    });

    testWidgets('is absent where the conversation carries no files', (tester) async {
      await tester.pumpWidget(info());

      expect(find.bySemanticsIdentifier(conversationMediaOpenId), findsNothing);
    });
  });
}
