import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/main/main.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'main_shell_harness.dart';

// The control before the title of a screen bar is the router's: close on a
// full screen dialog, back on a page pushed over another, nothing on a tab's
// root - where the title keeps the bar's start.
void main() {
  setUpAll(registerHarnessFallbacks);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder inBar(Finder bar, Finder what) => find.descendant(of: bar, matching: what);

  testWidgets('a tab root has no control before its title, settings closes, its pages go back', (tester) async {
    final appTime = await AppTime.init();
    final harness = MainShellHarness(initialSupported: ['extensions']);
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build(appTime));
    await settle(tester);

    final tabBar = find.byType(TabAppBar);
    expect(tabBar, findsOneWidget);
    expect(inBar(tabBar, find.byType(AutoLeadingButton)), findsNothing);
    expect(inBar(tabBar, find.byType(BackButton)), findsNothing);

    final screen = tester.element(find.byType(MainScreen));
    unawaited(AutoRouter.of(screen).push(const SettingsRouterPageRoute()));
    await settle(tester);
    expect(find.text('My account'), findsOneWidget);
    final settingsBar = find.byType(PageAppBar).last;
    expect(inBar(settingsBar, find.byType(CloseButton)), findsOneWidget);

    unawaited(AutoRouter.of(tester.element(settingsBar)).push(const LanguageScreenPageRoute()));
    await settle(tester);
    expect(find.text('Language'), findsWidgets);
    final languageBar = find.byType(PageAppBar).last;
    expect(inBar(languageBar, find.byType(BackButton)), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 5));
    }
  });
}
