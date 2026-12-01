import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/call_routing/call_routing.dart';
import 'package:webtrit_phone/features/contacts/contacts.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../../helpers/feature_access_factories.dart';
import '../../helpers/screen_presets.dart';
import '../../helpers/semantics.dart';

import 'package:webtrit_phone/features/contacts/features/contacts_local_tab/view/widgets/widgets.dart';

import 'contacts_tab_harness.dart';

class _MockContactsBloc extends MockBloc<ContactsEvent, ContactsState> implements ContactsBloc {}

class _MockStackRouter extends Mock implements StackRouter {}

void main() {
  late ContactsTabHarness harness;
  late _MockContactsBloc contactsBloc;
  late _MockStackRouter router;

  setUpAll(() {
    registerFallbackValue(const ContactsSourceTypeChanged(ContactSourceType.local));
    registerFallbackValue(ContactScreenPageRoute(contactId: 0));
    registerFallbackValue(const CallControlEvent.started(video: false));
  });

  setUp(() {
    harness = ContactsTabHarness();
    contactsBloc = _MockContactsBloc();
    router = _MockStackRouter();
    when(() => router.navigate(any())).thenAnswer((_) async {});
  });

  void shown(ContactSourceType sourceType, {String search = '', bool favorites = false}) {
    whenListen(
      contactsBloc,
      const Stream<ContactsState>.empty(),
      initialState: ContactsState(sourceType: sourceType, search: search, favorites: favorites),
    );
  }

  void external(ContactsExternalTabState state) {
    whenListen(harness.externalBloc, const Stream<ContactsExternalTabState>.empty(), initialState: state);
  }

  void local(ContactsLocalTabState state) {
    whenListen(harness.localBloc, const Stream<ContactsLocalTabState>.empty(), initialState: state);
    when(() => harness.localBloc.refresh()).thenAnswer((_) async {});
  }

  Widget source(BuildContext context, ContactSourceType sourceType, {bool markFavorites = false}) =>
      switch (sourceType) {
        ContactSourceType.local => BlocProvider<ContactsLocalTabBloc>.value(
          value: harness.localBloc,
          child: const ContactsLocalTab(),
        ),
        ContactSourceType.external => BlocProvider<ContactsExternalTabBloc>.value(
          value: harness.externalBloc,
          child: const ContactsExternalTab(),
        ),
      };

  Widget watchSource(BuildContext context, ContactSourceType sourceType) => switch (sourceType) {
    ContactSourceType.local => BlocProvider<ContactsLocalTabBloc>.value(
      value: harness.localBloc,
      child: const ContactsLocalTabWatch(),
    ),
    ContactSourceType.external => BlocProvider<ContactsExternalTabBloc>.value(
      value: harness.externalBloc,
      child: const ContactsExternalTabWatch(),
    ),
  };

  Widget app(Widget screen) {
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
            child: Provider<FeatureAccess>.value(
              value: featureAccessFor(createMockSystemInfo()),
              child: MultiBlocProvider(
                providers: [
                  BlocProvider<ContactsBloc>.value(value: contactsBloc),
                  BlocProvider<CallBloc>.value(value: harness.callBloc),
                  BlocProvider<CallRoutingCubit>.value(value: harness.callRoutingCubit),
                  Provider<AppLifecycle>.value(value: harness.appLifecycle),
                ],
                child: CallControllerScope(
                  controller: CallController(callBloc: harness.callBloc),
                  child: PresenceViewParams(
                    hybridPresenceSupport: false,
                    blfViaSipSupport: false,
                    presenceViaSipSupport: false,
                    child: screen,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget tabbed({List<ContactSourceType> sources = const [ContactSourceType.external, ContactSourceType.local]}) => app(
    ContactsScreen(
      watchTitle: 'Contacts',
      sourceTypes: sources,
      sourceTypeWidgetBuilder: source,
      sourceTypeWatchWidgetBuilder: watchSource,
    ),
  );

  final people = [for (var i = 1; i <= 20; i++) buildListContact(id: i, name: 'Person $i')];

  for (final preset in watchPresets) {
    testWidgets('on $preset the book is a list under the title, the chip and the search button, no tabs or bar', (
      tester,
    ) async {
      preset.apply(tester);
      final handle = tester.ensureSemantics();
      shown(ContactSourceType.external);
      external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
      local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));

      expect(await pumpCollectingOverflows(tester, tabbed()), isEmpty);

      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(TabBar), findsNothing);
      final title = tester.getRect(find.text('Contacts'));
      final separator = tester.getRect(find.byType(WatchSeparator));
      final chip = tester.getRect(find.byKey(contactsWatchSourceKey));
      final first = tester.getRect(find.byType(ContactsWatchTile).first);
      final search = tester.getRect(find.byType(WatchSearchRow));
      // The chip under the title, centred on the face as the filter of the
      // other lists, the search button under it, the separator, the rows.
      expect(title.bottom, lessThanOrEqualTo(chip.top));
      expect(
        chip.center.dx,
        moreOrLessEquals(tester.view.physicalSize.width / tester.view.devicePixelRatio / 2, epsilon: 1),
      );
      expect(chip.bottom, lessThanOrEqualTo(search.top));
      expect(search.width, moreOrLessEquals(chip.width, epsilon: 1));
      expect(search.bottom, lessThanOrEqualTo(separator.top));
      expect(separator.bottom, lessThanOrEqualTo(first.top));
      expect(find.text('Person 1'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(contactsWatchSourceId)).getSemanticsData().label,
        'Contact source: Cloud PBX',
      );
      // The list has no action of its own: no edge button.
      expect(find.byType(WatchEdgeButton), findsNothing);
      handle.dispose();
    });

    testWidgets('on $preset a tap opens the contact\'s page and calls nobody', (tester) async {
      preset.apply(tester);
      shown(ContactSourceType.external);
      external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
      local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
      await pumpCollectingOverflows(tester, tabbed());

      await tester.tap(find.text('Person 1'));
      await tester.pump();

      final route = verify(() => router.navigate(captureAny())).captured.single as ContactScreenPageRoute;
      expect(route.args?.contactId, 1);
      verifyNever(() => harness.callBloc.add(any()));
    });

    testWidgets('on $preset the book on its way is a loading page that keeps the chip where the list has it', (
      tester,
    ) async {
      preset.apply(tester);
      shown(ContactSourceType.external);
      external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
      local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
      await pumpCollectingOverflows(tester, tabbed());
      final onList = tester.getRect(find.byKey(contactsWatchSourceKey));

      external(const ContactsExternalTabState(status: ContactsExternalTabStatus.inProgress));
      // A tree of its own: the mocked blocs do not emit the change.
      await tester.pumpWidget(const SizedBox());
      expect(await pumpCollectingOverflows(tester, tabbed()), isEmpty);

      expect(find.byType(WatchStatePage), findsWidgets);
      final spinner = tester.getRect(find.byType(CircularProgressIndicator));
      final chip = tester.getRect(find.byKey(contactsWatchSourceKey));
      expect(chip, rectMoreOrLessEquals(onList, epsilon: 0.5));
      expect(chip.bottom, lessThanOrEqualTo(spinner.top));
      // Nothing to search yet.
      expect(find.byKey(contactsSearchInputKey), findsNothing);
    });

    testWidgets('on $preset an empty book keeps the chip where the list has it, the state under it', (tester) async {
      preset.apply(tester);
      shown(ContactSourceType.external);
      external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
      local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
      await pumpCollectingOverflows(tester, tabbed());
      final onList = tester.getRect(find.byKey(contactsWatchSourceKey));

      shown(ContactSourceType.local);
      // A tree of its own: the mocked blocs do not emit the change.
      await tester.pumpWidget(const SizedBox());
      expect(await pumpCollectingOverflows(tester, tabbed()), isEmpty);

      expect(find.byType(WatchStatePage), findsWidgets);
      final chip = tester.getRect(find.byKey(contactsWatchSourceKey));
      expect(chip, rectMoreOrLessEquals(onList, epsilon: 0.5));
      expect(chip.bottom, lessThanOrEqualTo(tester.getRect(find.text('No contacts')).top));
      // The next tap on the same spot lands on the chip: it shows the next book.
      await tester.tapAt(onList.center);
      verify(() => contactsBloc.add(any())).called(1);
    });

    testWidgets('on $preset no access to the phone book says so, opens the settings and keeps the chip', (
      tester,
    ) async {
      preset.apply(tester);
      final handle = tester.ensureSemantics();
      shown(ContactSourceType.local);
      external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
      local(const ContactsLocalTabState(status: ContactsLocalTabStatus.permissionFailure));

      expect(await pumpCollectingOverflows(tester, tabbed()), isEmpty);

      expect(find.text('There are no permissions to get your phone contacts'), findsOneWidget);
      expect(find.bySemanticsIdentifier(contactsLocalGrantAccessId), findsOneWidget);
      final chip = find.bySemanticsIdentifier(contactsWatchSourceId);
      expect(tester.getSemantics(chip).getSemanticsData().label, 'Contact source: Your phone');
      handle.dispose();
    });
  }

  testWidgets('the chip shows the next book through the tabs the phone keeps', (tester) async {
    watchPresets.first.apply(tester);
    final handle = tester.ensureSemantics();
    shown(ContactSourceType.external);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
    await pumpCollectingOverflows(tester, tabbed());

    await tapViaSemantics(tester, find.bySemanticsIdentifier(contactsWatchSourceId));
    await tester.pumpAndSettle();

    verify(() => contactsBloc.add(const ContactsSourceTypeChanged(ContactSourceType.local))).called(1);
    handle.dispose();
  });

  testWidgets('a phone book of only the shared contacts ends with the note that says so', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.local);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    local(ContactsLocalTabState(status: ContactsLocalTabStatus.success, contacts: people, selectionOnly: true));
    await pumpCollectingOverflows(tester, tabbed());

    await tester.scrollUntilVisible(
      find.byType(ContactsSelectionNotice),
      200,
      // The list's own: the hidden search field has a scrollable of its own.
      scrollable: find
          .descendant(
            of: find.byType(ContactsLocalTabWatch),
            matching: find.byWidgetPredicate(
              (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
            ),
          )
          .first,
    );
    expect(find.byType(ContactsSelectionNotice), findsOneWidget);
  });

  testWidgets('a unified section with no book left shows its favourites, not a blank face', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external);
    await pumpCollectingOverflows(
      tester,
      app(
        ContactsFilterScreen(
          watchTitle: 'Contacts',
          selections: const [ContactsFavoritesSelection()],
          sourceTypeWidgetBuilder: source,
          sourceTypeWatchWidgetBuilder: watchSource,
          favoritesWidgetBuilder: (context, {reorderMode = false, onReorderStart, onReorderEnd}) =>
              const Text('favourites', key: Key('favourites')),
          favoritesWatchWidgetBuilder: (context, body) => const Text('favourites', key: Key('favourites')),
        ),
      ),
    );

    expect(find.byKey(const Key('favourites')), findsOneWidget);
  });

  Widget unifiedWithFavorites(List<FavoriteWithContact>? favorites) => app(
    ContactsFilterScreen(
      watchTitle: 'Contacts',
      selections: const [ContactsSourceSelection(ContactSourceType.external), ContactsFavoritesSelection()],
      sourceTypeWidgetBuilder: source,
      sourceTypeWatchWidgetBuilder: watchSource,
      favoritesWidgetBuilder: (context, {reorderMode = false, onReorderStart, onReorderEnd}) => const SizedBox(),
      favoritesWatchWidgetBuilder: (context, body) =>
          body(context, favorites, (item, index) => Text(item.favorite.number)),
    ),
  );

  FavoriteWithContact favorite(String number) => (
    favorite: Favorite(
      number: number,
      sourceType: FavoriteSourceType.pbx,
      sourceId: number,
      label: 'work',
      position: 0,
    ),
    contact: null,
  );

  testWidgets('the favourites of a unified section are one more list of the chip, under the same row', (tester) async {
    final handle = tester.ensureSemantics();
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external, favorites: true);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    expect(
      await pumpCollectingOverflows(tester, unifiedWithFavorites([favorite('555008'), favorite('555004')])),
      isEmpty,
    );

    expect(find.text('Contacts'), findsOneWidget);
    expect(find.bySemanticsIdentifier(contactsSearchInputId), findsOneWidget);
    expect(find.byType(WatchSeparator), findsOneWidget);
    expect(find.text('555008'), findsOneWidget);
    final chip = find.bySemanticsIdentifier(contactsWatchSourceId);
    expect(tester.getSemantics(chip).getSemanticsData().label, 'Contact source: Favorites');
    await tapViaSemantics(tester, chip);

    verify(
      () => contactsBloc.add(const ContactsListSelectionChanged(ContactsSourceSelection(ContactSourceType.external))),
    ).called(1);
    handle.dispose();
  });

  testWidgets('the search narrows the favourites and says when it finds none', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external, favorites: true, search: '5004');
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    await pumpCollectingOverflows(tester, unifiedWithFavorites([favorite('555008'), favorite('555004')]));
    expect(find.text('555004'), findsOneWidget);
    expect(find.text('555008'), findsNothing);

    shown(ContactSourceType.external, favorites: true, search: 'zz');
    await pumpCollectingOverflows(tester, unifiedWithFavorites([favorite('555008')]));
    expect(find.text('No favorites found'), findsOneWidget);
    // The row stays, so the query can be changed.
    expect(find.bySemanticsIdentifier(contactsSearchInputId), findsOneWidget);
  });

  testWidgets('no favourites is the state page of an empty book, the chip under it', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external, favorites: true);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    expect(await pumpCollectingOverflows(tester, unifiedWithFavorites(const [])), isEmpty);

    expect(find.text('No favorites yet'), findsOneWidget);
    expect(find.text('Star a contact to add it'), findsOneWidget);
    expect(find.byKey(contactsWatchSourceKey), findsOneWidget);
  });

  testWidgets('a page or dialog over the list takes the search focus, so closing it brings no keyboard', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external, favorites: true);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    await pumpCollectingOverflows(tester, unifiedWithFavorites([favorite('555008')]));

    await tapViaSemantics(tester, find.bySemanticsIdentifier(contactsSearchInputId));
    await tester.pump();
    bool focused() => tester.widget<TextField>(find.byKey(contactsSearchInputKey)).focusNode!.hasFocus;
    expect(focused(), isTrue);

    final context = tester.element(find.byType(WatchSearchRow));
    unawaited(showDialog<void>(context: context, useRootNavigator: false, builder: (_) => const Text('over')));
    await tester.pumpAndSettle();
    Navigator.of(context).pop();
    await tester.pumpAndSettle();

    expect(focused(), isFalse);
    handle.dispose();
  });

  testWidgets('one book has no chip', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));

    await pumpCollectingOverflows(tester, tabbed(sources: const [ContactSourceType.external]));

    expect(find.byKey(contactsWatchSourceKey), findsNothing);
    expect(find.byType(ContactsWatchTile), findsWidgets);
  });

  testWidgets('a search that finds nothing keeps its field, so the query can be cleared', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external, search: 'zz');
    external(const ContactsExternalTabState(status: ContactsExternalTabStatus.success, searching: true));
    local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));

    expect(await pumpCollectingOverflows(tester, tabbed()), isEmpty);

    expect(find.text('No contacts found'), findsOneWidget);
    expect(find.byKey(contactsSearchInputKey), findsOneWidget);
    // The query on the search button, with its cross to clear it.
    expect(
      find.descendant(
        of: find.byType(WatchSearchRow),
        matching: find.byWidgetPredicate((widget) => widget is Text && widget.data == 'zz'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(contactsSearchInputClearKey), findsOneWidget);
  });

  testWidgets('a search that finds nothing while the cloud book syncs keeps its field, not a spinner', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external, search: 'zz');
    external(const ContactsExternalTabState(status: ContactsExternalTabStatus.inProgress, searching: true));
    local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));

    expect(await pumpCollectingOverflows(tester, tabbed()), isEmpty);

    expect(find.text('No contacts found'), findsOneWidget);
    expect(find.byKey(contactsSearchInputKey), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('no access to the phone book says so even with contacts read before', (tester) async {
    watchPresets.first.apply(tester);
    final handle = tester.ensureSemantics();
    shown(ContactSourceType.local);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    local(ContactsLocalTabState(status: ContactsLocalTabStatus.permissionFailure, contacts: people));

    await pumpCollectingOverflows(tester, tabbed());

    expect(find.text('There are no permissions to get your phone contacts'), findsOneWidget);
    expect(find.bySemanticsIdentifier(contactsLocalGrantAccessId), findsOneWidget);
    handle.dispose();
  });

  testWidgets('another book shows the query typed in the first one', (tester) async {
    watchPresets.first.apply(tester);
    final states = StreamController<ContactsState>();
    addTearDown(states.close);
    whenListen(contactsBloc, states.stream, initialState: const ContactsState(sourceType: ContactSourceType.external));
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    local(ContactsLocalTabState(status: ContactsLocalTabStatus.success, contacts: people));
    await pumpCollectingOverflows(tester, tabbed());

    // The query reaches the screen's bloc, then the other book is shown.
    states.add(const ContactsState(sourceType: ContactSourceType.external, search: 'Person'));
    await tester.pump();
    states.add(const ContactsState(sourceType: ContactSourceType.local, search: 'Person'));
    await tester.pump();

    final fields = tester.widgetList<EditableText>(find.byType(EditableText, skipOffstage: false));
    expect(fields.map((field) => field.controller.text), everyElement('Person'));
  });

  testWidgets('typing a letter that empties the list keeps the same field, so the keyboard stays', (tester) async {
    watchPresets.first.apply(tester);
    shown(ContactSourceType.external);
    final states = StreamController<ContactsExternalTabState>();
    addTearDown(states.close);
    whenListen(
      harness.externalBloc,
      states.stream,
      initialState: ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people),
    );
    local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
    await pumpCollectingOverflows(tester, tabbed());

    await tester.showKeyboard(find.byKey(contactsSearchInputKey));
    final field = tester.state(find.byType(EditableText));
    await tester.enterText(find.byKey(contactsSearchInputKey), 'q');
    states.add(const ContactsExternalTabState(status: ContactsExternalTabStatus.success, searching: true));
    await tester.pump();

    expect(find.text('No contacts found'), findsOneWidget);
    expect(tester.state(find.byType(EditableText)), same(field));
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('the search button opens the keyboard and shows the query; the cross clears it', (tester) async {
    watchPresets.first.apply(tester);
    final handle = tester.ensureSemantics();
    shown(ContactSourceType.external);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
    await pumpCollectingOverflows(tester, tabbed());
    final chipBefore = tester.getRect(find.byKey(contactsWatchSourceKey));

    final search = find.bySemanticsIdentifier(contactsSearchInputId);
    expect(tester.getSemantics(search).getSemanticsData().label, 'Search contacts');
    expect(tester.getSemantics(search).getSemanticsData().flagsCollection.isTextField, isFalse);

    await tapViaSemantics(tester, search);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    tester.testTextInput.enterText('Per');
    await tester.pump();
    // Shown on the button as it is typed: a Text of its own, not the hidden field.
    expect(
      find.descendant(
        of: find.byType(WatchSearchRow),
        matching: find.byWidgetPredicate((widget) => widget is Text && widget.data == 'Per'),
      ),
      findsOneWidget,
    );
    expect(tester.getSemantics(search).getSemanticsData().label, 'Search contacts: Per');
    verify(() => contactsBloc.add(const ContactsSearchChanged('Per'))).called(1);
    // The chip stays put over it.
    expect(tester.getRect(find.byKey(contactsWatchSourceKey)), rectMoreOrLessEquals(chipBefore, epsilon: 0.5));

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    verify(() => contactsBloc.add(const ContactsSearchSubmitted('Per'))).called(1);

    // The cross clears it; the button says Search again.
    await tapViaSemantics(tester, find.bySemanticsIdentifier(contactsSearchInputClearId));
    await tester.pump();
    verify(() => contactsBloc.add(const ContactsSearchChanged(''))).called(1);
    expect(tester.getSemantics(search).getSemanticsData().label, 'Search contacts');
    handle.dispose();
  });

  testWidgets('a failed cloud book offers Refresh on the edge', (tester) async {
    watchPresets.first.apply(tester);
    final handle = tester.ensureSemantics();
    shown(ContactSourceType.external);
    external(const ContactsExternalTabState(status: ContactsExternalTabStatus.failure));
    local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
    await pumpCollectingOverflows(tester, tabbed());

    await tapViaSemantics(tester, find.bySemanticsIdentifier(contactsWatchRefreshId));

    verify(() => harness.externalBloc.refresh()).called(1);
    handle.dispose();
  });

  testWidgets('the unified screen offers the books on the chip, not the favourites yet', (tester) async {
    watchPresets.first.apply(tester);
    final handle = tester.ensureSemantics();
    shown(ContactSourceType.external);
    external(ContactsExternalTabState(status: ContactsExternalTabStatus.success, contacts: people));
    local(const ContactsLocalTabState(status: ContactsLocalTabStatus.success));
    await pumpCollectingOverflows(
      tester,
      app(
        ContactsFilterScreen(
          watchTitle: 'Contacts',
          selections: const [
            ContactsSourceSelection(ContactSourceType.external),
            ContactsSourceSelection(ContactSourceType.local),
            ContactsFavoritesSelection(),
          ],
          sourceTypeWidgetBuilder: source,
          sourceTypeWatchWidgetBuilder: watchSource,
          favoritesWidgetBuilder: (context, {reorderMode = false, onReorderStart, onReorderEnd}) => const SizedBox(),
          favoritesWatchWidgetBuilder: (context, body) => const SizedBox(),
        ),
      ),
    );

    await tapViaSemantics(tester, find.bySemanticsIdentifier(contactsWatchSourceId));

    verify(() => contactsBloc.add(const ContactsListSelectionChanged(ContactsSourceSelection(ContactSourceType.local))))
        .called(1);
    handle.dispose();
  });
}
