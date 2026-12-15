import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/session_status/session_status.dart';
import 'package:webtrit_phone/features/user_info/user_info.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class _MockUserInfoCubit extends MockCubit<UserInfoState> implements UserInfoCubit {}

class _MockSessionStatusCubit extends MockCubit<SessionStatusState> implements SessionStatusCubit {}

/// Semantics nodes on screen that carry [identifier].
Iterable<SemanticsNode> _stateNode(String identifier) =>
    find.semantics.byPredicate((node) => node.getSemanticsData().identifier == identifier).evaluate();

void main() {
  late _MockUserInfoCubit userInfoCubit;
  late _MockSessionStatusCubit sessionStatusCubit;

  setUp(() {
    userInfoCubit = _MockUserInfoCubit();
    sessionStatusCubit = _MockSessionStatusCubit();
    when(() => userInfoCubit.state).thenReturn(const UserInfoState());
    when(() => sessionStatusCubit.state).thenReturn(const SessionStatusState());
  });

  Future<void> pumpBar(
    WidgetTester tester, {
    Widget? title,
    double? themeHeight,
    AppBarLeadingStyle? global,
    AppBarLeadingStyle? page,
    ThemeMode pageThemeMode = ThemeMode.system,
  }) async {
    await tester.pumpWidget(
      ThemeProvider(
        settings: const ThemeSettings(),
        lightDynamic: null,
        darkDynamic: null,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MultiBlocProvider(
            providers: [
              BlocProvider<UserInfoCubit>.value(value: userInfoCubit),
              BlocProvider<SessionStatusCubit>.value(value: sessionStatusCubit),
            ],
            // Read by the bar's own controls, which it shows only once the
            // session is up.
            child: AppBarParams(
              systemNotificationsEnabled: false,
              pullableCallDialogs: const [],
              child: Builder(
                builder: (context) => Theme(
                  data: Theme.of(context).copyWith(
                    appBarTheme: themeHeight == null ? null : AppBarTheme(toolbarHeight: themeHeight),
                    extensions: global == null ? null : [...Theme.of(context).extensions.values, global],
                  ),
                  child: Builder(
                    builder: (context) => ThemedScaffold(
                      contentThemeOverride: pageThemeMode,
                      appBarLeading: page,
                      appBar: TabAppBar(title: title),
                      body: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the account button keeps the whole minimum touch target', (tester) async {
    await pumpBar(tester);
    final handle = tester.ensureSemantics();

    // The bar is given the height of one touch target; a toolbar left at the
    // framework's taller default does not fit in it, and the button, centred
    // in the toolbar, loses its lower edge to the bar's.
    final rect = tester.getSemantics(find.bySemanticsIdentifier(accountButtonId)).rect;
    expect(rect.height, greaterThanOrEqualTo(kMinInteractiveDimension));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    handle.dispose();
  });

  for (final themeHeight in [40.0, 64.0]) {
    testWidgets('the bar and its account button are one touch target tall with a theme height of $themeHeight', (
      tester,
    ) async {
      await pumpBar(tester, themeHeight: themeHeight);

      // A lower title row of the theme once drew the account button under the
      // touch target, with an empty strip below it.
      expect(tester.getSize(find.byType(AppBar)).height, kMinInteractiveDimension);
      expect(tester.getSize(find.byKey(accountButtonKey)).height, kMinInteractiveDimension);
    });
  }

  testWidgets('the bar says connected once the session is up, and nothing out loud', (tester) async {
    final handle = tester.ensureSemantics();
    when(() => sessionStatusCubit.state)
        .thenReturn(const SessionStatusState(status: SessionStatus(signalingStatus: CallStatus.ready)));

    await pumpBar(tester, title: const Text('Recents'));

    expect(_stateNode(mainAppBarConnectionStatusConnectingId), isEmpty);
    final state = _stateNode(mainAppBarConnectionStatusConnectedId).single;
    // Whatever text a node carries is what a screen reader speaks.
    expect(state.getSemanticsData().label, isEmpty);
    expect(state.getSemanticsData().value, isEmpty);

    // TalkBack announces a newly opened tab by the node flagged as naming the
    // route; it keeps the screen's name and nothing else.
    final header = find.semantics.byPredicate((node) => node.getSemanticsData().flagsCollection.namesRoute);
    final data = header.evaluate().single.getSemanticsData();
    expect(data.label, 'Recents');
    expect(data.value, isEmpty);

    handle.dispose();
  });

  testWidgets('exactly one of the two states is on screen in every session state', (tester) async {
    // A run reads the absence of both as a build without the ids, not as
    // "not connected" - so neither may ever be missing, and both never shown.
    final handle = tester.ensureSemantics();

    for (final signalingStatus in CallStatus.values) {
      for (final pushTokenError in [null, 'failed']) {
        final status = SessionStatus(signalingStatus: signalingStatus, pushTokenError: pushTokenError);
        when(() => sessionStatusCubit.state).thenReturn(SessionStatusState(status: status));

        // A fresh bar for every state: the mock never emits, so a bar left in
        // place would keep showing the state it was first built with.
        await tester.pumpWidget(const SizedBox());
        await pumpBar(tester, title: const Text('Recents'));

        final connected = _stateNode(mainAppBarConnectionStatusConnectedId).length;
        final connecting = _stateNode(mainAppBarConnectionStatusConnectingId).length;
        expect(connected + connecting, 1, reason: '$status');
        expect(connected, status.isReady ? 1 : 0, reason: '$status');
      }
    }

    handle.dispose();
  });

  group('the brand picture in the corner', () {
    final picture = ThemeSvgAsset.fromUri(
      'memory:${base64Encode(utf8.encode('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"/>'))}',
    );
    const ready = SessionStatusState(status: SessionStatus(signalingStatus: CallStatus.ready));

    setUp(() => when(() => sessionStatusCubit.state).thenReturn(ready));

    testWidgets('the global picture is drawn before the title', (tester) async {
      await pumpBar(
        tester,
        title: const Text('Recents'),
        global: AppBarLeadingStyle(picture: picture, width: 32, height: 32),
      );

      final slot = tester.getRect(find.byType(AppBarLeadingSlot));
      expect(slot.left, 0, reason: 'the slot is the bar leading widget, from the bar edge');
      expect(tester.getRect(find.text('Recents')).left, greaterThanOrEqualTo(slot.right));
    });

    testWidgets('a page that hides the picture leaves the corner empty', (tester) async {
      await pumpBar(
        tester,
        title: const Text('Recents'),
        global: AppBarLeadingStyle(picture: picture, width: 32, height: 32),
        page: AppBarLeadingStyle.none,
      );

      expect(find.byType(AppBarLeadingSlot), findsNothing);
    });

    testWidgets('a page that recolours its whole bar still draws its own picture', (tester) async {
      await pumpBar(
        tester,
        title: const Text('Keypad'),
        page: AppBarLeadingStyle(picture: picture, width: 48, height: 32),
        pageThemeMode: ThemeMode.dark,
      );

      expect(tester.getSize(find.byType(AppBarLeadingSlot)).width, 48);
    });

    testWidgets('a title the brand hides behind its picture still names the screen', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpBar(
        tester,
        title: const Text('Recents'),
        global: AppBarLeadingStyle(picture: picture, width: 40, height: 40, showTitle: false),
      );

      // TalkBack announces a newly opened tab by the node flagged as naming
      // the route; with the name hidden that node must still carry it.
      final header = find.semantics.byPredicate((node) => node.getSemanticsData().flagsCollection.namesRoute);
      expect(header.evaluate().single.getSemanticsData().label, 'Recents');
      expect(tester.takeException(), isNull);

      handle.dispose();
    });

    testWidgets('a picture wider than the bar can give it does not reach the account button', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpBar(
        tester,
        title: const Text('Recents'),
        global: AppBarLeadingStyle(picture: picture, width: 300, height: 36, showTitle: false),
      );

      expect(tester.getRect(find.byType(AppBarLeadingSlot)).width, lessThanOrEqualTo(160));
      expect(tester.takeException(), isNull);
    });
  });

  group('AppBarLeadingSlot.boxSize', () {
    const bar = (barHeight: 48.0, barWidth: 360.0);
    Size box(AppBarLeadingStyle style) =>
        AppBarLeadingSlot.boxSize(style, barHeight: bar.barHeight, barWidth: bar.barWidth);

    test('a box that fits is kept as configured, padding included', () {
      expect(box(const AppBarLeadingStyle(width: 28, height: 28, padding: EdgeInsets.all(4))), const Size(36, 36));
    });

    test('a box taller than the bar shrinks whole, keeping its proportions', () {
      expect(box(const AppBarLeadingStyle(width: 64, height: 64)), const Size(48, 48));
    });

    test('a box wider than half the bar gives up width only', () {
      final size = box(const AppBarLeadingStyle(width: 300, height: 32, margin: EdgeInsets.only(left: 12, right: 8)));

      expect(size, const Size(360 / 2 - 20, 32));
    });

    test('a margin that leaves no room shrinks the box to nothing, never below', () {
      expect(
        box(const AppBarLeadingStyle(width: 32, height: 32, margin: EdgeInsets.symmetric(vertical: 30))),
        Size.zero,
      );
      expect(
        box(const AppBarLeadingStyle(width: 32, height: 32, margin: EdgeInsets.symmetric(horizontal: 100))),
        const Size(0, 32),
      );
    });

    test('with no height the box takes the bar height less the margin', () {
      expect(box(const AppBarLeadingStyle(margin: EdgeInsets.symmetric(vertical: 4))), const Size(40, 40));
    });
  });
}
