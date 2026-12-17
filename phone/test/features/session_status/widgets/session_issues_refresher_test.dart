import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/push_delivery/bloc/push_delivery_cubit.dart';
import 'package:webtrit_phone/features/session_status/session_status.dart';

import '../../../mocks/fake_app_lifecycle.dart';

class _MockSessionStatusCubit extends MockCubit<SessionStatusState> implements SessionStatusCubit {}

class _MockPushDeliveryCubit extends MockCubit<PushDeliveryState> implements PushDeliveryCubit {}

/// The microphone and the full-screen call permission are granted on a system
/// screen, so the issue badge reads them again each time the user comes back.
/// The same return is the push delivery check's turn to look at the network.
void main() {
  late _MockSessionStatusCubit cubit;
  late _MockPushDeliveryCubit pushDelivery;
  late FakeAppLifecycle lifecycle;

  setUp(() {
    cubit = _MockSessionStatusCubit();
    when(() => cubit.state).thenReturn(const SessionStatusState());
    when(() => cubit.refreshPermissionIssues()).thenAnswer((_) async {});
    pushDelivery = _MockPushDeliveryCubit();
    when(() => pushDelivery.state).thenReturn(const PushDeliveryState());
    lifecycle = FakeAppLifecycle(initial: AppLifecycleState.paused);
  });

  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    Provider<AppLifecycle>.value(
      value: lifecycle,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionStatusCubit>.value(value: cubit),
          BlocProvider<PushDeliveryCubit>.value(value: pushDelivery),
        ],
        child: const SessionIssuesRefresher(child: SizedBox()),
      ),
    ),
  );

  testWidgets('coming back to the app reads the permission issues again', (tester) async {
    await mount(tester);
    verifyNever(() => cubit.refreshPermissionIssues());

    lifecycle.current = AppLifecycleState.resumed;
    verify(() => cubit.refreshPermissionIssues()).called(1);
    verify(() => pushDelivery.onResumed()).called(1);

    lifecycle.current = AppLifecycleState.paused;
    lifecycle.current = AppLifecycleState.resumed;
    verify(() => cubit.refreshPermissionIssues()).called(1);
  });
}
