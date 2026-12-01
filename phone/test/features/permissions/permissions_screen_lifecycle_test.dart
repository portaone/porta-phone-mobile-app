import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:provider/provider.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/features/permissions/permissions.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import '../../mocks/fake_app_lifecycle.dart';

class _MockPermissionsCubit extends MockCubit<PermissionsState> implements PermissionsCubit {}

/// A permission is granted on the system settings screen, so the screen reads
/// the permissions again each time the user comes back to the app.
void main() {
  late _MockPermissionsCubit cubit;
  late FakeAppLifecycle lifecycle;

  setUp(() {
    cubit = _MockPermissionsCubit();
    when(() => cubit.state).thenReturn(const PermissionsState());
    lifecycle = FakeAppLifecycle(initial: AppLifecycleState.paused);
  });

  Future<void> mount(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Provider<AppLifecycle>.value(
        value: lifecycle,
        child: BlocProvider<PermissionsCubit>.value(value: cubit, child: const PermissionsScreen()),
      ),
    ),
  );

  testWidgets('coming back from the system settings checks the permissions again', (tester) async {
    await mount(tester);
    verifyNever(() => cubit.checkPermissions());

    lifecycle.current = AppLifecycleState.inactive;
    lifecycle.current = AppLifecycleState.resumed;

    verify(() => cubit.checkPermissions()).called(1);
  });

  testWidgets('leaving the front checks nothing: inactive, hidden, paused, detached', (tester) async {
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

    verifyNever(() => cubit.checkPermissions());
  });
}
