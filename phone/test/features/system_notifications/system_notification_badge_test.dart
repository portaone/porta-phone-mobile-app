import 'package:bloc_test/bloc_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/system_notifications/system_notifications.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import '../../helpers/helpers.dart';

class _MockCounterCubit extends MockCubit<int> implements SystemNotificationsCounterCubit {}

void main() {
  Widget buildTestable(SystemNotificationsCounterCubit cubit) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BlocProvider<SystemNotificationsCounterCubit>.value(
          value: cubit,
          child: const SystemNotificationsBadge(),
        ),
      ),
    );
  }

  testWidgets('the bell is targetable by id and names the unseen count only when there is one', (tester) async {
    final handle = tester.ensureSemantics();

    for (final (count, label) in [(3, 'Notifications, 3'), (0, 'Notifications')]) {
      final cubit = _MockCounterCubit();
      whenListen(cubit, const Stream<int>.empty(), initialState: count);
      await tester.pumpWidget(buildTestable(cubit));

      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(systemNotificationsBadgeId),
        label: label,
        identifier: systemNotificationsBadgeId,
        isButton: true,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    }

    handle.dispose();

    // Let the widget's unseen-count polling loop notice the disposal and stop,
    // so no timer outlives the test.
    await tester.pump(const Duration(seconds: 20));
  });
}
