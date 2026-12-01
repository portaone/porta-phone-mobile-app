// The Network settings, the screen of an incoming call type and the push delivery row of the
// Diagnostic screen with its sheet, in their states, as pictures
// in build/look/ - see test/helpers/look.dart.
// LOOK=1 fvm flutter test test/look/push_delivery_look_test.dart --update-goldens
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/features/settings/features/diagnostic/widgets/widgets.dart';
import 'package:webtrit_phone/features/settings/features/network/bloc/network_cubit.dart';
import 'package:webtrit_phone/features/settings/features/network/models/models.dart';
import 'package:webtrit_phone/features/settings/features/network/view/incoming_call_type_screen.dart';
import 'package:webtrit_phone/features/settings/settings.dart';
import 'package:webtrit_phone/features/settings/widgets/session_status_list_tile.dart';
import 'package:webtrit_phone/features/settings/widgets/user_info_list_tile.dart';
import 'package:webtrit_phone/models/models.dart';

import '../helpers/look.dart';
import '../helpers/shipped_theme.dart';
import '../helpers/stack_router.dart';

class _MockNetworkCubit extends MockCubit<NetworkState> implements NetworkCubit {}

class _MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState> implements SettingsBloc {}

class _MockPushDeliveryCubit extends MockCubit<PushDeliveryState> implements PushDeliveryCubit {}

const _passed = PushDeliveryStepStatus.passed;
const _failed = PushDeliveryStepStatus.failed;

void main() {
  setUpAll(() async {
    if (lookRequested) await loadRealFonts();
  });

  Future<void> pumpUnder(
    WidgetTester tester,
    PushDeliveryState delivery,
    IncomingCallType selected,
    Widget child,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final network = _MockNetworkCubit();
    when(() => network.state).thenReturn(
      NetworkState(
        incomingCallTypeModels: [
          for (final type in IncomingCallType.values) IncomingCallTypeModel(type, type == selected),
        ],
      ),
    );
    final pushDelivery = _MockPushDeliveryCubit();
    when(() => pushDelivery.state).thenReturn(delivery);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<NetworkCubit>.value(value: network),
          BlocProvider<PushDeliveryCubit>.value(value: pushDelivery),
        ],
        child: withShippedTheme(withRootStackRouter(child)),
      ),
    );
  }

  /// The Network settings list.
  void list(String name, PushDeliveryState delivery, {IncomingCallType selected = IncomingCallType.pushNotification}) {
    testWidgets('look network_$name', skip: lookSkipReason != null, (tester) async {
      await pumpUnder(tester, delivery, selected, const NetworkScreen());
      await lookAt('network_$name');
    });
  }

  /// The screen of one incoming call type.
  void type(
    String name,
    IncomingCallType type,
    PushDeliveryState delivery, {
    IncomingCallType selected = IncomingCallType.pushNotification,
  }) {
    testWidgets('look network_type_$name', skip: lookSkipReason != null, (tester) async {
      await pumpUnder(tester, delivery, selected, IncomingCallTypeScreen(type: type, onOpenDiagnostic: () {}));
      await lookAt('network_type_$name');
    });
  }

  /// The push delivery row of the Diagnostic screen with its sheet opened.
  void sheet(String name, PushDeliveryState delivery) {
    testWidgets('look diagnostic_push_$name', skip: lookSkipReason != null, (tester) async {
      await pumpUnder(
        tester,
        delivery,
        IncomingCallType.pushNotification,
        const Scaffold(body: SafeArea(child: DiagnosticPushDeliveryItem())),
      );
      await tester.tap(find.byType(ListTile));
      // No pumpAndSettle: a running step spins forever.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await lookAt('diagnostic_push_$name');
    });
  }

  const notDelivered = PushDeliveryState(
    supported: true,
    verdict: PushDeliveryVerdict.notDelivered,
    steps: {
      PushDeliveryStep.pushService: _passed,
      PushDeliveryStep.pushToken: _passed,
      PushDeliveryStep.deliveryChannel: _failed,
      PushDeliveryStep.testPush: _failed,
    },
  );
  const delivered = PushDeliveryState(
    supported: true,
    verdict: PushDeliveryVerdict.delivered,
    steps: {
      PushDeliveryStep.pushService: _passed,
      PushDeliveryStep.pushToken: _passed,
      PushDeliveryStep.deliveryChannel: _passed,
      PushDeliveryStep.testPush: _passed,
    },
  );
  const persistent = PushDeliveryState(supported: true, pushMode: false, verdict: PushDeliveryVerdict.notDelivered);

  list('0_push_in_use', delivered);
  list('1_push_blocked', notDelivered);
  list('2_persistent_in_use', persistent, selected: IncomingCallType.socket);

  type('0_push_blocked', IncomingCallType.pushNotification, notDelivered);
  type('1_persistent_off', IncomingCallType.socket, notDelivered);
  type('2_push_in_use', IncomingCallType.pushNotification, delivered);
  type('3_persistent_in_use', IncomingCallType.socket, persistent, selected: IncomingCallType.socket);

  sheet('0_unknown', const PushDeliveryState(supported: true));
  sheet(
    '1_running',
    const PushDeliveryState(
      supported: true,
      running: true,
      steps: {
        PushDeliveryStep.pushService: _passed,
        PushDeliveryStep.pushToken: _passed,
        PushDeliveryStep.deliveryChannel: PushDeliveryStepStatus.running,
      },
    ),
  );
  sheet('2_delivered', delivered);
  sheet('3_not_delivered', notDelivered);
  sheet(
    '4_no_backend',
    const PushDeliveryState(
      supported: true,
      verdict: PushDeliveryVerdict.notDelivered,
      steps: {
        PushDeliveryStep.pushService: _passed,
        PushDeliveryStep.pushToken: _passed,
        PushDeliveryStep.deliveryChannel: _failed,
        PushDeliveryStep.testPush: PushDeliveryStepStatus.skipped,
      },
    ),
  );
  sheet(
    '5_no_play_services',
    const PushDeliveryState(
      supported: true,
      verdict: PushDeliveryVerdict.notDelivered,
      steps: {PushDeliveryStep.pushService: _failed},
    ),
  );

  // The account header of Settings: where the side issue shows.
  void header(String name, SessionIssue? issue) {
    testWidgets('look settings_header_$name', skip: lookSkipReason != null, (tester) async {
      tester.view.physicalSize = const Size(1080, 760);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      final settings = _MockSettingsBloc();
      when(() => settings.state).thenReturn(const SettingsState(progress: false));

      await tester.pumpWidget(
        BlocProvider<SettingsBloc>.value(
          value: settings,
          child: withShippedTheme(
            Scaffold(
              body: Column(
                children: [
                  const SizedBox(height: 24),
                  UserInfoListTile(topIssue: issue),
                  SessionStatusListTile(
                    status: const SessionStatus(signalingStatus: CallStatus.ready),
                    topIssue: issue,
                    registered: true,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await lookAt('settings_header_$name');
    });
  }

  header('0_master', null);
  header(
    '1_push_issue',
    const SessionIssue(id: SessionIssueId.pushDeliveryUnavailable, severity: SessionIssueSeverity.warning),
  );
}
