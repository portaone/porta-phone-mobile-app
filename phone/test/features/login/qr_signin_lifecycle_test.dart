import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/login/login.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import '../../mocks/fake_app_lifecycle.dart';

class _MockQrSigninCubit extends MockCubit<QrSigninState> implements QrSigninCubit {}

class _MockLoginCubit extends MockCubit<LoginState> implements LoginCubit {}

/// A camera that writes down when it is started and stopped.
class _Camera extends MobileScannerPlatform {
  final log = <String>[];

  @override
  Stream<BarcodeCapture?> get barcodesStream => const Stream.empty();

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const SizedBox();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    log.add('start');
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.unavailable,
      size: Size(640, 480),
    );
  }

  @override
  Future<void> stop() async => log.add('stop');

  @override
  Future<void> pause() async => log.add('pause');

  @override
  Future<void> updateScanWindow(Rect? window) async {}

  @override
  Future<void> dispose() async {}
}

/// The screen hands the scanner its own controller, so the scanner widget does
/// not follow the app lifecycle for it: the screen stops the camera when the
/// app loses focus and starts it again, after a fresh look at the camera
/// permission, when the app is back in front.
void main() {
  late _MockQrSigninCubit qrCubit;
  late _MockLoginCubit loginCubit;
  late FakeAppLifecycle lifecycle;
  late _Camera camera;
  late MobileScannerPlatform platformBefore;

  setUp(() {
    qrCubit = _MockQrSigninCubit();
    when(() => qrCubit.state).thenReturn(const QrSigninState(status: QrSigninStatus.scanning));
    when(() => qrCubit.recheckPermission()).thenAnswer((_) async {});
    loginCubit = _MockLoginCubit();
    when(() => loginCubit.state).thenReturn(const LoginState());
    lifecycle = FakeAppLifecycle();
    platformBefore = MobileScannerPlatform.instance;
    camera = _Camera();
    MobileScannerPlatform.instance = camera;
  });

  tearDown(() => MobileScannerPlatform.instance = platformBefore);

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MultiProvider(
            providers: [
              BlocProvider<QrSigninCubit>.value(value: qrCubit),
              BlocProvider<LoginCubit>.value(value: loginCubit),
              Provider<AppLifecycle>.value(value: lifecycle),
            ],
            child: const LoginQrSigninScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> moveTo(WidgetTester tester, AppLifecycleState state) async {
    lifecycle.current = state;
    await tester.pump();
  }

  testWidgets('losing focus stops the camera, and coming back rechecks the permission and starts it', (tester) async {
    await mount(tester);
    expect(camera.log, ['start'], reason: 'the scanner starts the camera it is shown with');

    await moveTo(tester, AppLifecycleState.inactive);
    expect(camera.log, ['start', 'stop']);
    verifyNever(() => qrCubit.recheckPermission());

    await moveTo(tester, AppLifecycleState.resumed);
    expect(camera.log, ['start', 'stop', 'start']);
    verify(() => qrCubit.recheckPermission()).called(1);
  });

  testWidgets('hidden, paused and detached leave the camera and the permission alone', (tester) async {
    await mount(tester);

    for (final state in [AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.detached]) {
      await moveTo(tester, state);
    }

    expect(camera.log, ['start']);
    verifyNever(() => qrCubit.recheckPermission());
  });

  testWidgets('without the scanner on screen coming back rechecks the permission only', (tester) async {
    when(() => qrCubit.state).thenReturn(const QrSigninState(status: QrSigninStatus.permissionRequired));
    await mount(tester);

    await moveTo(tester, AppLifecycleState.inactive);
    await moveTo(tester, AppLifecycleState.resumed);

    expect(camera.log, isEmpty);
    verify(() => qrCubit.recheckPermission()).called(1);
  });
}
