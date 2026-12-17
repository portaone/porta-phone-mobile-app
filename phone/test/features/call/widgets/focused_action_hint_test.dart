import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

Widget _buildSubject({
  required String focusedName,
  List<String> willBeHeldNames = const [],
  List<String> willBeEndedNames = const [],
}) {
  return MaterialApp(
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: FocusedActionHint(
        focusedName: focusedName,
        willBeHeldNames: willBeHeldNames,
        willBeEndedNames: willBeEndedNames,
      ),
    ),
  );
}

void main() {
  group('FocusedActionHint', () {
    testWidgets('joins multiple affected names', (tester) async {
      await tester.pumpWidget(
        _buildSubject(focusedName: 'Boris Klein', willBeHeldNames: const ['Anna Marchenko', 'Clara Diaz']),
      );
      final context = tester.element(find.byType(FocusedActionHint));

      expect(
        find.text(context.l10n.call_FocusedActionHint_willBeHeld('Anna Marchenko, Clara Diaz'), findRichText: true),
        findsOneWidget,
      );
    });
  });
}
