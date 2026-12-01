import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/router/main_shell.dart';
import 'package:webtrit_phone/data/data.dart';

import 'main_shell_harness.dart';

// The shell hands the app's one lifecycle source to what it builds for the
// session: the signaling reconnect policy and the refresher of the permission
// issues. These tests move that source and watch what the session does.
void main() {
  setUpAll(registerHarnessFallbacks);

  late MainShellHarness harness;

  Future<void> mountShell(WidgetTester tester) async {
    final appTime = await AppTime.init();
    harness = MainShellHarness(initialSupported: ['extensions']);
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build(appTime));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(MainShell), findsOneWidget);
  }

  Future<void> unmountShell(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 5));
    }
  }

  Future<void> moveTo(WidgetTester tester, AppLifecycleState state) async {
    harness.appLifecycle.current = state;
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('coming back to the app connects the session signaling at once; leaving the front does not', (
    tester,
  ) async {
    await mountShell(tester);
    final module = harness.signalingFactory.created.single;
    await tester.pump(const Duration(seconds: 2));
    final before = module.connects;

    await moveTo(tester, AppLifecycleState.inactive);
    await moveTo(tester, AppLifecycleState.hidden);
    await moveTo(tester, AppLifecycleState.paused);
    expect(module.connects, before, reason: 'going away asks for no connection');

    await moveTo(tester, AppLifecycleState.resumed);
    expect(module.connects, before + 1);

    await unmountShell(tester);
  });

  testWidgets('coming back to the app reads the permission issues again; leaving the front does not', (tester) async {
    await mountShell(tester);
    clearInteractions(harness.appPermissions);

    await moveTo(tester, AppLifecycleState.inactive);
    await moveTo(tester, AppLifecycleState.hidden);
    await moveTo(tester, AppLifecycleState.paused);
    verifyNever(() => harness.appPermissions.isPermissionGranted(any()));

    await moveTo(tester, AppLifecycleState.resumed);
    verify(() => harness.appPermissions.isPermissionGranted(any())).called(greaterThan(0));

    await unmountShell(tester);
  });
}
