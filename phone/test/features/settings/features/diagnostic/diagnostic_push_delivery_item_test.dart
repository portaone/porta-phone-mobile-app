import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/features/settings/features/diagnostic/widgets/widgets.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../../../helpers/shipped_theme.dart';

class _MockPushDeliveryCubit extends MockCubit<PushDeliveryState> implements PushDeliveryCubit {}

const _notDelivered = PushDeliveryState(
  supported: true,
  verdict: PushDeliveryVerdict.notDelivered,
  steps: {
    PushDeliveryStep.pushService: PushDeliveryStepStatus.passed,
    PushDeliveryStep.pushToken: PushDeliveryStepStatus.passed,
    PushDeliveryStep.deliveryChannel: PushDeliveryStepStatus.failed,
    PushDeliveryStep.testPush: PushDeliveryStepStatus.skipped,
  },
);

/// Push delivery as a row of the Diagnostic screen and the sheet it opens.
void main() {
  late _MockPushDeliveryCubit cubit;

  Future<void> pump(WidgetTester tester, PushDeliveryState state) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    cubit = _MockPushDeliveryCubit();
    when(() => cubit.state).thenReturn(state);
    when(() => cubit.runManualCheck()).thenAnswer((_) async {});
    when(() => cubit.dismissWarning()).thenAnswer((_) async {});

    await tester.pumpWidget(
      BlocProvider<PushDeliveryCubit>.value(
        value: cubit,
        child: withShippedTheme(const Scaffold(body: DiagnosticPushDeliveryItem())),
      ),
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byType(ListTile));
    // No pumpAndSettle: a running check spins forever.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the row says what the check concluded, in words and by its identifier', (tester) async {
    await pump(tester, const PushDeliveryState(supported: true));
    expect(find.bySemanticsIdentifier('pushDeliveryRowUnknown'), findsOneWidget);
    expect(find.text('Push notifications'), findsOneWidget);
    expect(find.text('Not checked on this network yet.'), findsOneWidget);

    await pump(tester, const PushDeliveryState(supported: true, verdict: PushDeliveryVerdict.delivered));
    expect(find.bySemanticsIdentifier('pushDeliveryRowDelivered'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    await pump(tester, _notDelivered);
    expect(find.bySemanticsIdentifier('pushDeliveryRowNotDelivered'), findsOneWidget);
    expect(find.text('Push notifications are not delivered on this network'), findsOneWidget);

    await pump(tester, const PushDeliveryState(supported: true, running: true));
    expect(find.bySemanticsIdentifier('pushDeliveryRowRunning'), findsOneWidget);

    await pump(tester, _notDelivered.copyWith(offline: true, steps: const {}));
    expect(find.bySemanticsIdentifier('pushDeliveryRowOffline'), findsOneWidget);
  });

  testWidgets('where the check is not supported there is no row', (tester) async {
    await pump(tester, const PushDeliveryState());

    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('a tap opens the sheet with the steps, and the check runs from there', (tester) async {
    await pump(tester, const PushDeliveryState(supported: true));
    expect(find.text('Check now'), findsNothing);

    await open(tester);

    expect(find.bySemanticsIdentifier('pushDeliveryVerdictUnknown'), findsOneWidget);
    expect(find.text('Google Play services'), findsOneWidget);
    expect(find.text('Connection to the push server'), findsOneWidget);
    expect(find.text("Don't warn on this network"), findsNothing);

    await tester.tap(find.bySemanticsIdentifier('pushDeliveryCheckButton'));
    verify(() => cubit.runManualCheck()).called(1);
  });

  testWidgets('pushes not arriving: the sheet says which step failed and can close the warning', (tester) async {
    await pump(tester, _notDelivered);
    await open(tester);

    expect(find.bySemanticsIdentifier('pushDeliveryVerdictNotDelivered'), findsOneWidget);
    expect(find.bySemanticsIdentifier('pushDeliveryStepPushServicePassed'), findsOneWidget);
    expect(find.bySemanticsIdentifier('pushDeliveryStepPushTokenPassed'), findsOneWidget);
    expect(find.bySemanticsIdentifier('pushDeliveryStepDeliveryChannelFailed'), findsOneWidget);
    expect(find.bySemanticsIdentifier('pushDeliveryStepTestPushSkipped'), findsOneWidget);
    expect(find.text('This network does not let the phone reach the push server.'), findsOneWidget);
    expect(find.textContaining('persistent'), findsNothing, reason: 'the type is changed in the Network settings');

    await tester.tap(find.bySemanticsIdentifier('pushDeliveryDismissButton'));
    verify(() => cubit.dismissWarning()).called(1);
  });

  testWidgets('a closed warning is not offered to be closed again', (tester) async {
    await pump(tester, _notDelivered.copyWith(dismissed: true));
    await open(tester);

    expect(find.bySemanticsIdentifier('pushDeliveryVerdictNotDelivered'), findsOneWidget);
    expect(find.text("Don't warn on this network"), findsNothing);
  });

  testWidgets('a running check says so by its identifiers and cannot be started again', (tester) async {
    await pump(
      tester,
      const PushDeliveryState(
        supported: true,
        running: true,
        steps: {PushDeliveryStep.pushService: PushDeliveryStepStatus.running},
      ),
    );
    await open(tester);

    expect(find.bySemanticsIdentifier('pushDeliveryVerdictRunning'), findsOneWidget);
    expect(find.bySemanticsIdentifier('pushDeliveryStepPushServiceRunning'), findsOneWidget);
    expect(find.bySemanticsIdentifier('pushDeliveryStepTestPushPending'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull);
  });

  testWidgets('a check asked offline says so and closes nothing', (tester) async {
    await pump(tester, _notDelivered.copyWith(offline: true, steps: const {}));
    await open(tester);

    expect(find.bySemanticsIdentifier('pushDeliveryVerdictOffline'), findsOneWidget);
    expect(find.textContaining('No connection to the server'), findsWidgets);
    expect(find.text("Don't warn on this network"), findsNothing);
    expect(find.text('Check now'), findsOneWidget);
  });
}
