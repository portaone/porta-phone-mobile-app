import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auto_route/auto_route.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/router/app_router.dart';

import 'package:webtrit_phone/features/push_delivery/push_delivery.dart';
import 'package:webtrit_phone/features/settings/features/network/bloc/network_cubit.dart';
import 'package:webtrit_phone/features/settings/features/network/models/models.dart';
import 'package:webtrit_phone/features/settings/features/network/view/incoming_call_type_screen.dart';
import 'package:webtrit_phone/features/settings/settings.dart';
import 'package:webtrit_phone/models/models.dart';

import '../../helpers/shipped_theme.dart';
import '../../helpers/stack_router.dart';

class _MockNetworkCubit extends MockCubit<NetworkState> implements NetworkCubit {}

class _MockPushDeliveryCubit extends MockCubit<PushDeliveryState> implements PushDeliveryCubit {}

const _pushRow = 'settingsIncomingCallTypeRowPushNotification';
const _socketRow = 'settingsIncomingCallTypeRowSocket';
const _pushWarning = 'settingsIncomingCallTypeWarningPushNotification';
const _pushOption = 'settingsIncomingCallTypeOptionPushNotification';
const _socketOption = 'settingsIncomingCallTypeOptionSocket';
const _caption = 'Push notifications are not delivered on this network';

const _notDelivered = PushDeliveryState(supported: true, verdict: PushDeliveryVerdict.notDelivered);

/// The handset Network settings: a list of the incoming call types, each opening
/// the screen of that type, where it is described and turned on.
void main() {
  late _MockNetworkCubit network;
  late _MockPushDeliveryCubit pushDelivery;
  late List<IncomingCallTypeModel> models;
  late List<PageRouteInfo> pushed;

  setUpAll(() => registerFallbackValue(IncomingCallTypeModel(IncomingCallType.socket, false)));

  Widget provide(Widget child) => MultiBlocProvider(
    providers: [
      BlocProvider<NetworkCubit>.value(value: network),
      BlocProvider<PushDeliveryCubit>.value(value: pushDelivery),
    ],
    child: withShippedTheme(withRootStackRouter(child, pushed: pushed)),
  );

  void arrange(WidgetTester tester, PushDeliveryState delivery, IncomingCallType selected) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    pushed = [];
    models = [for (final type in IncomingCallType.values) IncomingCallTypeModel(type, type == selected)];
    network = _MockNetworkCubit();
    when(() => network.state).thenReturn(NetworkState(incomingCallTypeModels: models));
    when(() => network.selectIncomingCallType(any())).thenAnswer((_) async {});
    pushDelivery = _MockPushDeliveryCubit();
    when(() => pushDelivery.state).thenReturn(delivery);
  }

  Future<void> pumpList(
    WidgetTester tester, {
    PushDeliveryState delivery = const PushDeliveryState(supported: true),
    IncomingCallType selected = IncomingCallType.pushNotification,
  }) async {
    arrange(tester, delivery, selected);
    await tester.pumpWidget(provide(const NetworkScreen()));
  }

  Future<VoidCallback> pumpType(
    WidgetTester tester,
    IncomingCallType type, {
    PushDeliveryState delivery = const PushDeliveryState(supported: true),
    IncomingCallType selected = IncomingCallType.pushNotification,
  }) async {
    arrange(tester, delivery, selected);
    var opened = 0;
    await tester.pumpWidget(provide(IncomingCallTypeScreen(type: type, onOpenDiagnostic: () => opened++)));
    return () => expect(opened, 1, reason: 'the link leads to the Diagnostic screen');
  }

  IncomingCallTypeModel model(IncomingCallType type) => models.firstWhere((m) => m.incomingCallType == type);

  group('the list', () {
    testWidgets('an item per type under the group title, the one in use says so, each one opens', (tester) async {
      await pumpList(tester);

      expect(find.text('Incoming Call Delivery'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_pushRow), findsOneWidget);
      expect(find.bySemanticsIdentifier(_socketRow), findsOneWidget);
      expect(find.textContaining('In use'), findsOneWidget);
      expect(find.textContaining('Wakes the app for a call.'), findsOneWidget);
      expect(find.textContaining('Keeps its own connection to the server.'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_right), findsNWidgets(2));
      expect(find.byType(Radio<IncomingCallTypeModel?>), findsNothing);
      expect(find.text('Check now'), findsNothing, reason: 'the check lives on the Diagnostic screen');
    });

    testWidgets('a tap on an item opens the screen of that type through the router and switches nothing', (
      tester,
    ) async {
      await pumpList(tester);

      await tester.tap(find.bySemanticsIdentifier(_socketRow));
      await tester.pump();

      expect(pushed.map((route) => route.routeName), [IncomingCallTypeScreenPageRoute.name]);
      expect((pushed.single.args! as IncomingCallTypeScreenPageRouteArgs).type, 'socket');
      verifyNever(() => network.selectIncomingCallType(any()));
    });

    testWidgets('pushes not arriving: a warning sign after the name and no line more', (tester) async {
      await pumpList(tester);
      final height = tester.getSize(find.bySemanticsIdentifier(_pushRow)).height;
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
      expect(find.bySemanticsIdentifier(_pushWarning), findsNothing);

      await pumpList(tester, delivery: _notDelivered);

      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.bySemanticsIdentifier(_pushWarning), findsOneWidget);
      expect(
        find.bySemanticsIdentifier(_pushRow),
        findsOneWidget,
        reason: 'the item keeps its own id under the warning',
      );
      expect(find.text(_caption), findsNothing, reason: 'what is wrong is said on the screen of the type');
      expect(tester.getSize(find.bySemanticsIdentifier(_pushRow)).height, height, reason: 'the list does not move');
    });

    testWidgets('a closed warning and the persistent connection show no sign', (tester) async {
      await pumpList(tester, delivery: _notDelivered.copyWith(dismissed: true));
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);

      await pumpList(tester, delivery: _notDelivered.copyWith(pushMode: false), selected: IncomingCallType.socket);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
      expect(find.bySemanticsIdentifier(_pushWarning), findsNothing);
    });
  });

  group('the screen of a type', () {
    testWidgets('the type in use: its description and state, no button', (tester) async {
      await pumpType(tester, IncomingCallType.pushNotification);

      expect(find.text('Push Notification'), findsOneWidget);
      expect(find.textContaining('sends a push notification to the phone'), findsOneWidget);
      expect(find.bySemanticsIdentifier('settingsIncomingCallTypeStatusActive'), findsOneWidget);
      expect(find.text('In use'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_pushOption), findsNothing);
      expect(find.text('Use this method'), findsNothing);
      expect(find.text('Open Diagnostic'), findsNothing);
    });

    testWidgets('a type that is off is turned on by its one button', (tester) async {
      await pumpType(tester, IncomingCallType.socket);

      expect(find.bySemanticsIdentifier('settingsIncomingCallTypeStatusInactive'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier(_socketOption));
      verify(() => network.selectIncomingCallType(model(IncomingCallType.socket))).called(1);
    });

    testWidgets('pushes not arriving: the push screen says so and leads to the check', (tester) async {
      final expectOpened = await pumpType(tester, IncomingCallType.pushNotification, delivery: _notDelivered);

      expect(find.bySemanticsIdentifier('settingsIncomingCallTypePushWarning'), findsOneWidget);
      expect(find.text('On this network'), findsOneWidget);
      expect(find.text(_caption), findsOneWidget);
      expect(find.text('Check now'), findsNothing, reason: 'the check itself is not here');

      await tester.tap(find.bySemanticsIdentifier('pushDeliveryOpenDiagnosticButton'));
      expectOpened();
    });

    testWidgets('the warning is only on the push screen, and only while it warns', (tester) async {
      await pumpType(tester, IncomingCallType.socket, delivery: _notDelivered);
      expect(find.text(_caption), findsNothing);

      await pumpType(tester, IncomingCallType.pushNotification, delivery: _notDelivered.copyWith(dismissed: true));
      expect(find.text(_caption), findsNothing);

      await pumpType(
        tester,
        IncomingCallType.pushNotification,
        delivery: _notDelivered.copyWith(pushMode: false),
        selected: IncomingCallType.socket,
      );
      expect(find.text(_caption), findsNothing);
      expect(find.bySemanticsIdentifier(_pushOption), findsOneWidget, reason: 'push can be turned back on');
    });
  });
}
