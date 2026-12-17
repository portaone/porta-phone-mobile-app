import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/widgets/session_app_bar.dart';
import 'package:webtrit_phone/features/register_status/register_status.dart';
import 'package:webtrit_phone/features/session_status/session_status.dart';
import 'package:webtrit_phone/features/settings/settings.dart';
import 'package:webtrit_phone/features/user_info/user_info.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';

class _MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState> implements SettingsBloc {}

class _MockUserInfoCubit extends MockCubit<UserInfoState> implements UserInfoCubit {}

class _MockSessionStatusCubit extends MockCubit<SessionStatusState> implements SessionStatusCubit {}

class _MockRegisterStatusCubit extends MockCubit<RegisterStatus> implements RegisterStatusCubit {}

class _MockStackRouter extends Mock implements StackRouter {}

StackRouter _router() {
  final router = _MockStackRouter();
  when(
    () => router.canPop(
      ignoreChildRoutes: any(named: 'ignoreChildRoutes'),
      ignoreParentRoutes: any(named: 'ignoreParentRoutes'),
      ignorePagelessRoutes: any(named: 'ignorePagelessRoutes'),
    ),
  ).thenReturn(false);
  when(() => router.topPage).thenReturn(null);
  when(() => router.pagelessRoutesObserver).thenReturn(PagelessRoutesObserver());
  return router;
}

Widget _presence(Widget child) => PresenceViewParams(
  hybridPresenceSupport: false,
  blfViaSipSupport: false,
  presenceViaSipSupport: false,
  child: child,
);

void main() {
  const info = UserInfo(
    numbers: Numbers(main: '555002'),
    aliasName: 'User 555002',
  );

  late _MockSettingsBloc settingsBloc;
  late _MockUserInfoCubit userInfoCubit;
  late _MockSessionStatusCubit sessionStatusCubit;
  late _MockRegisterStatusCubit registerStatusCubit;

  setUp(() {
    settingsBloc = _MockSettingsBloc();
    userInfoCubit = _MockUserInfoCubit();
    sessionStatusCubit = _MockSessionStatusCubit();
    registerStatusCubit = _MockRegisterStatusCubit();

    when(() => settingsBloc.state).thenReturn(const SettingsState(progress: false));
    when(() => userInfoCubit.state).thenReturn(const UserInfoState(userInfo: info));
    when(() => sessionStatusCubit.state).thenReturn(const SessionStatusState());
    when(() => registerStatusCubit.state).thenReturn(const RegisterStatus(value: true));
    when(() => registerStatusCubit.fetchStatus()).thenAnswer((_) async => true);
    when(() => userInfoCubit.refresh()).thenAnswer((_) async => true);
  });

  Widget wrapScreen({SessionAppBarStrip? player}) {
    final router = _router();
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
            child: MultiBlocProvider(
              providers: [
                BlocProvider<SettingsBloc>.value(value: settingsBloc),
                BlocProvider<UserInfoCubit>.value(value: userInfoCubit),
                BlocProvider<SessionStatusCubit>.value(value: sessionStatusCubit),
                BlocProvider<RegisterStatusCubit>.value(value: registerStatusCubit),
              ],
              child: ChangeNotifierProvider<SessionAppBarStrip?>.value(
                value: player,
                child: _presence(const SettingsScreen(sections: [], sessionsEnabled: false)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> pullDown(WidgetTester tester, {PointerDeviceKind kind = PointerDeviceKind.touch}) async {
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000, deviceKind: kind);
    await tester.pumpAndSettle();
  }

  testWidgets('pulling the account list down asks for the status again and refetches the user record', (tester) async {
    await tester.pumpWidget(wrapScreen());

    await pullDown(tester);

    verify(() => registerStatusCubit.fetchStatus()).called(1);
    // The record carries the balance; before this the pull could not update it.
    verify(() => userInfoCubit.refresh()).called(1);
  });

  testWidgets('the list can be pulled with a mouse as well', (tester) async {
    // Material lists ignore a mouse drag by default, and on the web build a
    // mouse is the only pointer there is - the refresh would be unreachable.
    await tester.pumpWidget(wrapScreen());

    await pullDown(tester, kind: PointerDeviceKind.mouse);

    verify(() => registerStatusCubit.fetchStatus()).called(1);
  });

  testWidgets('a failed status or user record fetch explains itself, with one snack bar when both fail', (
    tester,
  ) async {
    for (final (statusOk, recordOk) in [(false, true), (true, false), (false, false)]) {
      when(() => registerStatusCubit.fetchStatus()).thenAnswer((_) async => statusOk);
      when(() => userInfoCubit.refresh()).thenAnswer((_) async => recordOk);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrapScreen());

      await pullDown(tester);

      expect(find.byType(SnackBar), findsOneWidget, reason: 'status ok: $statusOk, record ok: $recordOk');
    }
  });

  testWidgets('the indicator stays up until the user record cycle completes', (tester) async {
    // The gesture must wait for the polling task, not for the request to be
    // merely started; an early completion would hide a fetch still in flight.
    final cycle = Completer<bool>();
    when(() => userInfoCubit.refresh()).thenAnswer((_) => cycle.future);
    await tester.pumpWidget(wrapScreen());

    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    cycle.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the account card starts below the mini player under the title', (tester) async {
    final player = SessionAppBarStrip(child: const SizedBox())..extent = 1;
    addTearDown(player.dispose);
    await tester.pumpWidget(wrapScreen(player: player));
    await tester.pump();

    final bar = tester.getBottomLeft(find.byType(AppBar)).dy;
    expect(bar, greaterThan(kToolbarHeight));
    expect(tester.getTopLeft(find.text('User 555002')).dy, greaterThanOrEqualTo(bar));
  });
}
