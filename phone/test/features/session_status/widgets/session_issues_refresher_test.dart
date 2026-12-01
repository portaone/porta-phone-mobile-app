import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/session_status/session_status.dart';

import '../../../mocks/fake_app_lifecycle.dart';

class _MockSessionStatusCubit extends MockCubit<SessionStatusState> implements SessionStatusCubit {}

/// The microphone and the full-screen call permission are granted on a system
/// screen, so the issue badge reads them again each time the user comes back.
void main() {
  late _MockSessionStatusCubit cubit;
  late FakeAppLifecycle lifecycle;

  setUp(() {
    cubit = _MockSessionStatusCubit();
    when(() => cubit.state).thenReturn(const SessionStatusState());
    when(() => cubit.refreshPermissionIssues()).thenAnswer((_) async {});
    lifecycle = FakeAppLifecycle(initial: AppLifecycleState.paused);
  });

  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    Provider<AppLifecycle>.value(
      value: lifecycle,
      child: BlocProvider<SessionStatusCubit>.value(
        value: cubit,
        child: const SessionIssuesRefresher(child: SizedBox()),
      ),
    ),
  );

  testWidgets('coming back to the app reads the permission issues again', (tester) async {
    await mount(tester);
    verifyNever(() => cubit.refreshPermissionIssues());

    lifecycle.current = AppLifecycleState.resumed;
    verify(() => cubit.refreshPermissionIssues()).called(1);

    lifecycle.current = AppLifecycleState.paused;
    lifecycle.current = AppLifecycleState.resumed;
    verify(() => cubit.refreshPermissionIssues()).called(1);
  });

  testWidgets('leaving the front reads nothing: inactive, hidden, paused, detached', (tester) async {
    lifecycle.current = AppLifecycleState.resumed;
    await mount(tester);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      lifecycle.current = state;
    }

    verifyNever(() => cubit.refreshPermissionIssues());
  });

  testWidgets('once the shell is gone a return to the app reads nothing', (tester) async {
    await mount(tester);
    await tester.pumpWidget(Provider<AppLifecycle>.value(value: lifecycle, child: const SizedBox()));

    lifecycle.current = AppLifecycleState.resumed;

    verifyNever(() => cubit.refreshPermissionIssues());
  });
}
