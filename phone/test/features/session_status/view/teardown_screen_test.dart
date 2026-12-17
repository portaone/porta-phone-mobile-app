import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart' show MockPlatformInterfaceMixin;

// ignore: depend_on_referenced_packages
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart'
    show SignalingServicePlatform;

import 'package:webtrit_phone/blocs/app/app_bloc.dart';
import 'package:webtrit_phone/features/session_status/view/teardown_screen.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

// ---------------------------------------------------------------------------
// Fakes / Mocks
// ---------------------------------------------------------------------------

class _MockAppBloc extends MockBloc<AppEvent, AppState> implements AppBloc {}

AppState _appState({AppLogoutReason? logoutReason}) => AppState(
  logoutReason: logoutReason,
  themeMode: ThemeMode.system,
  locale: const Locale('en'),
  userAgreementStatus: AgreementStatus.accepted,
  contactsAgreementStatus: AgreementStatus.accepted,
);

/// Fake platform that records the order in which operations are invoked.
/// Shared [callLog] lets tests verify ordering across stopService and add().
class _FakePlatform extends Fake with MockPlatformInterfaceMixin implements SignalingServicePlatform {
  final List<String> callLog = [];

  @override
  Future<void> stopService() async => callLog.add('stopService');
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

Widget _buildSubject(_MockAppBloc appBloc) {
  return MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: BlocProvider<AppBloc>.value(value: appBloc, child: const TeardownScreen()),
  );
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  late _MockAppBloc appBloc;
  late _FakePlatform platform;

  setUpAll(() {
    registerFallbackValue(const AppCleanupRequested());
  });

  setUp(() {
    appBloc = _MockAppBloc();
    when(() => appBloc.state).thenReturn(_appState());
    platform = _FakePlatform();
    SignalingServicePlatform.instance = platform;
  });

  group('TeardownScreen', () {
    testWidgets('stopService() is called before AppCleanupRequested', (tester) async {
      when(() => appBloc.add(any())).thenAnswer((invocation) {
        if (invocation.positionalArguments.first is AppCleanupRequested) {
          platform.callLog.add('AppCleanupRequested');
        }
      });

      await tester.pumpWidget(_buildSubject(appBloc));
      await tester.pump();

      expect(platform.callLog, ['stopService', 'AppCleanupRequested']);
    });

    testWidgets('names the logout reason only for an account not found or a password to change', (tester) async {
      for (final reason in [
        AppLogoutReason.userNotFound,
        AppLogoutReason.passwordChangeRequired,
        AppLogoutReason.userRequest,
      ]) {
        when(() => appBloc.state).thenReturn(_appState(logoutReason: reason));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(_buildSubject(appBloc));

        final l10n = tester.element(find.byType(TeardownScreen)).l10n;
        expect(
          find.text(l10n.notifications_errorSnackBar_accountNotFound),
          reason == AppLogoutReason.userNotFound ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(l10n.account_selfCarePasswordExpired_message),
          reason == AppLogoutReason.passwordChangeRequired ? findsOneWidget : findsNothing,
        );
      }
    });
  });
}
