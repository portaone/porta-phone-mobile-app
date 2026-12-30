import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../../helpers/screen_presets.dart';
import '../../helpers/semantics.dart';

class _MockChatConversationsCubit extends MockCubit<ChatConversationsState> implements ChatConversationsCubit {}

class _MockConversationsSearchCubit extends MockCubit<ConversationsSearchState> implements ConversationsSearchCubit {}

class _MockMessagingBloc extends MockBloc<MessagingEvent, MessagingState> implements MessagingBloc {}

class _MockUnreadCountCubit extends MockCubit<UnreadCountState> implements UnreadCountCubit {}

class _MockContactsRepository extends Mock implements ContactsRepository {}

class _MockPhoenixSocket extends Mock implements PhoenixSocket {}

class _MockStackRouter extends Mock implements StackRouter {}

final _now = DateTime(2026, 11, 10, 12);

Chat _chat(int id, {ChatType type = ChatType.direct, String? name}) => Chat(
  id: id,
  type: type,
  name: name,
  createdAt: _now,
  updatedAt: _now,
  members: [
    ChatMember(id: id * 10, chatId: id, userId: 'me', groupAuthorities: null),
    ChatMember(id: id * 10 + 1, chatId: id, userId: 'peer$id', groupAuthorities: null),
  ],
);

ChatMessage _message(int chatId, String content) => ChatMessage(
  id: chatId,
  idKey: 'k$chatId',
  senderId: 'peer$chatId',
  chatId: chatId,
  replyToId: null,
  forwardFromId: null,
  authorId: null,
  content: content,
  createdAt: _now,
  updatedAt: _now,
  editedAt: null,
  deletedAt: null,
);

void main() {
  late _MockChatConversationsCubit chats;
  late _MockConversationsSearchCubit search;
  late _MockMessagingBloc messaging;
  late _MockUnreadCountCubit unread;
  late _MockContactsRepository contacts;
  late _MockStackRouter router;

  void connection(ConnectionStatus status) {
    final state = MessagingState.initial(
      'me',
      _MockPhoenixSocket(),
      const MessagingConfig(
        coreSmsSupport: true,
        coreChatsSupport: true,
        tabEnabled: true,
        groupChatSupport: true,
        contactInfoVideoCallSupport: false,
      ),
    ).copyWith(status: status);
    whenListen(messaging, const Stream<MessagingState>.empty(), initialState: state);
  }

  setUpAll(() {
    registerFallbackValue(ChatConversationScreenPageRoute());
    registerFallbackValue(ContactSourceType.external);
  });

  setUp(() {
    chats = _MockChatConversationsCubit();
    search = _MockConversationsSearchCubit();
    whenListen(search, const Stream<ConversationsSearchState>.empty(), initialState: ConversationsSearchState.none);
    messaging = _MockMessagingBloc();
    unread = _MockUnreadCountCubit();
    contacts = _MockContactsRepository();
    router = _MockStackRouter();
    when(() => router.navigate(any(), onFailure: any(named: 'onFailure'))).thenAnswer((_) async {});
    when(
      () =>
          contacts.watchContactBySourceWithPhonesAndEmails(any(), any(), fetchIfMissing: any(named: 'fetchIfMissing')),
    ).thenAnswer((_) => Stream.value(null));
    when(() => unread.state).thenReturn(UnreadCountState.initial());
    connection(ConnectionStatus.connected);
  });

  void shown(List<ChatConversationEntry> list, {List<ChatConversationEntry>? toShow, bool initialising = false}) {
    whenListen(
      chats,
      const Stream<ChatConversationsState>.empty(),
      initialState: ChatConversationsState(conversations: list, initialising: initialising),
    );
    // An empty toShow is the lists narrowed by a query that finds nothing.
    if (toShow != null && toShow.isEmpty) {
      whenListen(
        search,
        const Stream<ConversationsSearchState>.empty(),
        initialState: ConversationsSearchState(query: 'nothing matches this'),
      );
    }
  }

  final list = <ChatConversationEntry>[
    (chat: _chat(1, type: ChatType.group, name: 'Team'), message: _message(1, 'See you at five')),
    (chat: _chat(2), message: null),
  ];

  Widget app({
    String query = '',
    ValueChanged<ConversationsTab>? onSelected,
    VoidCallback? onNew,
    List<ConversationsTab> tabs = const [ConversationsTab.chat, ConversationsTab.sms],
  }) {
    return ThemeProvider(
      settings: const ThemeSettings(),
      lightDynamic: null,
      darkDynamic: null,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RouterScope(
          controller: router,
          inheritableObserversBuilder: () => const [],
          stateHash: 0,
          navigatorObservers: const [],
          child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: PresenceViewParams(
              hybridPresenceSupport: false,
              blfViaSipSupport: false,
              presenceViaSipSupport: false,
              child: RepositoryProvider<ContactsRepository>.value(
                value: contacts,
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<ChatConversationsCubit>.value(value: chats),
                    BlocProvider<ConversationsSearchCubit>.value(value: search),
                    BlocProvider<MessagingBloc>.value(value: messaging),
                    BlocProvider<UnreadCountCubit>.value(value: unread),
                  ],
                  child: Scaffold(
                    body: ConversationsWatchBody(
                      section: WatchSection(
                        title: 'Chats',
                        options: tabs,
                        selected: ConversationsTab.chat,
                        onSelected: onSelected ?? (_) {},
                      ),
                      query: query,
                      onSearch: (_) {},
                      onNew: onNew ?? () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final preset in watchPresets) {
    testWidgets('on $preset the chats are rows under the list pill and the search button, New chat on the edge', (
      tester,
    ) async {
      preset.apply(tester);
      shown(list);
      expect(await pumpCollectingOverflows(tester, app()), isEmpty);

      expect(find.text('Chats'), findsOneWidget);
      final pill = tester.getRect(find.byKey(conversationsWatchListKey));
      expect(
        pill.center.dx,
        moreOrLessEquals(tester.view.physicalSize.width / tester.view.devicePixelRatio / 2, epsilon: 1),
      );
      final search = tester.getRect(find.byType(WatchSearchRow));
      expect(pill.bottom, lessThanOrEqualTo(search.top));
      expect(search.bottom, lessThanOrEqualTo(tester.getRect(find.byType(WatchSeparator)).top));
      expect(find.descendant(of: find.byType(WatchSearchRow), matching: find.text('Search chats')), findsOneWidget);
      // New chat, the list's action, is the edge button.
      expect(find.descendant(of: find.byType(WatchEdgeButton), matching: find.text('New chat')), findsOneWidget);
      expect(find.text('Team'), findsOneWidget);
      expect(find.text('See you at five'), findsOneWidget);
      expect(find.text('No messages yet', skipOffstage: false), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('on $preset no conversations keeps the pill where the list has it, New chat on the edge', (
      tester,
    ) async {
      preset.apply(tester);
      shown(list);
      await pumpCollectingOverflows(tester, app());
      final onList = tester.getRect(find.byKey(conversationsWatchListKey));

      // A tree of its own: the mocked cubits do not emit the change.
      await tester.pumpWidget(const SizedBox());
      shown(const []);
      expect(await pumpCollectingOverflows(tester, app()), isEmpty);

      expect(find.text('No conversations started yet'), findsOneWidget);
      final pill = tester.getRect(find.byKey(conversationsWatchListKey));
      expect(pill, rectMoreOrLessEquals(onList, epsilon: 0.5));
      expect(pill.bottom, lessThanOrEqualTo(tester.getRect(find.text('No conversations started yet')).top));
      expect(find.bySemanticsIdentifier(conversationsNewId), findsOneWidget);
      expect(find.text('Search chats'), findsNothing);
    });
  }

  testWidgets('the unread count is the row end mark and is said after the row', (tester) async {
    final handle = tester.ensureSemantics();
    watchPresets.first.apply(tester);
    shown(list);
    when(() => unread.state).thenReturn(UnreadCountState.fromCountPerChat({1: 3}, {}));
    await tester.pumpWidget(app());
    await tester.pump();

    expect(find.byType(CountBadge), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Team, See you at five, .*3')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a tap on a row opens the conversation', (tester) async {
    final handle = tester.ensureSemantics();
    watchPresets.first.apply(tester);
    shown(list);
    await tester.pumpWidget(app());
    await tester.pump();

    await tapViaSemantics(tester, find.bySemanticsLabel('Team, See you at five'));

    verify(() => router.navigate(ChatConversationScreenPageRoute(chatId: 1), onFailure: any(named: 'onFailure')))
        .called(1);
    handle.dispose();
  });

  testWidgets('New chat is the edge button, and the pill shows the other list', (tester) async {
    final handle = tester.ensureSemantics();
    watchPresets.first.apply(tester);
    shown(list);
    var started = 0;
    ConversationsTab? selected;
    await tester.pumpWidget(app(onNew: () => started++, onSelected: (tab) => selected = tab));
    await tester.pump();

    // New chat waits at the end of the list, as Material 3's edge button.
    final scrollable = find
        .byWidgetPredicate((widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down)
        .first;
    await tester.drag(scrollable, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tapViaSemantics(tester, find.bySemanticsIdentifier(conversationsNewId));
    expect(started, 1);
    await tester.drag(scrollable, const Offset(0, 600));
    await tester.pumpAndSettle();

    // Said as what it is, as the contacts' source pill.
    expect(find.bySemanticsLabel('List: Messages'), findsOneWidget);
    await tapViaSemantics(tester, find.bySemanticsIdentifier(conversationsWatchListId));
    expect(selected, ConversationsTab.sms);
    handle.dispose();
  });

  testWidgets('with one list there is no pill; the search button heads the list', (tester) async {
    watchPresets.first.apply(tester);
    shown(list);
    await tester.pumpWidget(app(tabs: const [ConversationsTab.chat]));
    await tester.pump();

    expect(find.bySemanticsIdentifier(conversationsWatchListId), findsNothing);
    expect(find.descendant(of: find.byType(WatchSearchRow), matching: find.text('Search chats')), findsOneWidget);
  });

  testWidgets('on its way the list says how the chat connection stands', (tester) async {
    watchPresets.first.apply(tester);
    shown(const [], initialising: true);
    connection(ConnectionStatus.connecting);
    await tester.pumpWidget(app());

    expect(find.byType(WatchSpinner), findsOneWidget);
    expect(find.text('Connecting to chats'), findsOneWidget);
  });

  testWidgets('a search that finds nothing stays the list, a line saying so, New chat at hand', (tester) async {
    watchPresets.first.apply(tester);
    shown(list, toShow: const []);
    await tester.pumpWidget(app(query: 'zz'));
    await tester.pump();

    expect(find.text('No conversations found'), findsOneWidget);
    expect(find.bySemanticsIdentifier(conversationsSearchInputId), findsOneWidget);
    // The query on the search button, with its cross to clear it.
    expect(
      find.descendant(
        of: find.byType(WatchSearchRow),
        matching: find.byWidgetPredicate((widget) => widget is Text && widget.data == 'zz'),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsIdentifier(conversationsSearchInputClearId), findsOneWidget);
    // Nothing found under the query: a new chat is the way on.
    expect(find.bySemanticsIdentifier(conversationsNewId), findsOneWidget);
  });

  testWidgets('the query cleared before the lists narrow back stays the list, not the empty page', (tester) async {
    watchPresets.first.apply(tester);
    // The lists narrow a moment after the query changes: the query is gone,
    // the rows the last search left are still none.
    shown(list, toShow: const []);
    await tester.pumpWidget(app());
    await tester.pump();

    expect(find.text('No conversations started yet'), findsNothing);
    expect(find.bySemanticsIdentifier(conversationsSearchInputId), findsOneWidget);
    expect(find.text('No conversations found'), findsOneWidget);
  });
}
