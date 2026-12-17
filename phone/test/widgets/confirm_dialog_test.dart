import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../helpers/helpers.dart';
import '../helpers/screen_presets.dart';

void main() {
  /// Opens the dialog and hands back what the caller is left holding. The
  /// answer is captured by the button that opened it, so it can only be read
  /// after the dialog is gone - which is the whole point of asserting it.
  Future<Future<bool?> Function()> open(
    WidgetTester tester, {
    String? content,
    bool dangerous = false,
    ThemeData? theme,
  }) async {
    bool? answer;
    var answered = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                answer = dangerous
                    ? await ConfirmDialog.showDangerous(context, title: 'Leave this group?', content: content)
                    : await ConfirmDialog.show(context, title: 'Leave this group?', content: content);
                answered = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    return () async {
      await tester.pumpAndSettle();
      expect(answered, isTrue, reason: 'the dialog never came back to the caller');
      return answer;
    };
  }

  testWidgets('a question that stands on its own is shown without a second line, one that needs more keeps it', (
    tester,
  ) async {
    // The dialog the messaging screens used to carry had a question and nothing
    // else; asking them to repeat it in smaller type below would read worse.
    await open(tester);

    expect(find.text('Leave this group?'), findsOneWidget);
    expect(tester.widget<AlertDialog>(find.byType(AlertDialog)).content, isNull);

    await tester.tap(find.byKey(confirmDialogNoButtonKey));
    await tester.pumpAndSettle();
    await open(tester, content: 'It will be removed from the account.');

    expect(find.text('Leave this group?'), findsOneWidget);
    expect(find.text('It will be removed from the account.'), findsOneWidget);
  });

  testWidgets('yes comes back as yes and no as no, found and pressed by their identifiers', (tester) async {
    // Both buttons pop, so "the dialog closed" says nothing about which of them
    // was pressed - the answer is what the caller acts on.
    final handle = tester.ensureSemantics();

    for (final (id, label, expected) in [
      (confirmDialogYesButtonId, 'Yes', true),
      (confirmDialogNoButtonId, 'No', false),
    ]) {
      final answer = await open(tester, dangerous: true);

      final button = find.bySemanticsIdentifier(id);
      expect(tester.getSemantics(button).getSemanticsData().label, label);

      await tapViaSemantics(tester, button);

      expect(await answer(), expected);
      expect(find.byType(AlertDialog), findsNothing);
    }

    handle.dispose();
  });

  for (final preset in watchPresets) {
    testWidgets('on $preset the question takes the whole face and still answers yes and no', (tester) async {
      preset.apply(tester);
      final handle = tester.ensureSemantics();

      for (final (id, label, expected) in [
        (confirmDialogYesButtonId, 'Yes', true),
        (confirmDialogNoButtonId, 'No', false),
      ]) {
        final answer = await open(tester, dangerous: true, content: 'It will be removed from the account.');

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(WatchConfirm), findsOneWidget);
        expect(find.text('Leave this group?'), findsOneWidget);
        expect(find.text('It will be removed from the account.'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final button = find.bySemanticsIdentifier(id);
        expect(tester.getSemantics(button).getSemanticsData().label, label);

        await tapViaSemantics(tester, button);

        expect(await answer(), expected);
        expect(find.byType(WatchConfirm), findsNothing);
      }

      handle.dispose();
    });
  }

  // Colours and semantics do not depend on the size of the face: one watch is enough.
  final watch = watchPresets.first;

  testWidgets('on $watch yes keeps the colour the theme gives it, a destructive yes the one for such actions', (
    tester,
  ) async {
    watch.apply(tester);
    for (final (dangerous, brand) in [(true, const Color(0xFFE65100)), (false, const Color(0xFF1565C0))]) {
      final style = TextButton.styleFrom(foregroundColor: brand);
      await open(
        tester,
        dangerous: dangerous,
        theme: ThemeData(
          extensions: [
            ConfirmDialogStyles(
              primary: dangerous
                  ? ConfirmDialogStyle(activeButtonStyle2: style)
                  : ConfirmDialogStyle(defaultButtonStyle: style),
            ),
          ],
        ),
      );

      final yes = tester.widget<ButtonStyleButton>(
        find.descendant(of: find.byKey(confirmDialogYesButtonKey), matching: find.bySubtype<ButtonStyleButton>()).first,
      );
      expect(yes.style?.backgroundColor?.resolve(const {}), brand, reason: 'dangerous: $dangerous');

      await tester.tap(find.byKey(confirmDialogNoButtonKey));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('on $watch the face takes the dialog theme surface and text colours', (tester) async {
    watch.apply(tester);
    await open(
      tester,
      content: 'It will be removed from the account.',
      theme: ThemeData(
        dialogTheme: const DialogThemeData(
          backgroundColor: Color(0xFF202020),
          titleTextStyle: TextStyle(color: Color(0xFFFFFFFF)),
          contentTextStyle: TextStyle(color: Color(0xFFCCCCCC)),
        ),
      ),
    );

    expect(tester.widget<Dialog>(find.byType(Dialog)).backgroundColor, const Color(0xFF202020));
    expect(tester.widget<Text>(find.text('Leave this group?')).style?.color, const Color(0xFFFFFFFF));
    expect(
      tester.widget<Text>(find.text('It will be removed from the account.')).style?.color,
      const Color(0xFFCCCCCC),
    );
  });

  testWidgets('on $watch the face is announced as an alert, as the phone card is; on Apple platforms by the question', (
    tester,
  ) async {
    watch.apply(tester);
    final handle = tester.ensureSemantics();
    final route = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.namesRoute == true && widget.properties.scopesRoute == true,
    );

    await open(tester);

    expect(route, findsOneWidget);
    expect(tester.widget<Semantics>(route).properties.label, const DefaultMaterialLocalizations().alertDialogLabel);
    expect(tester.widget<Dialog>(find.byType(Dialog)).semanticsRole, SemanticsRole.alertDialog);

    await tester.tap(find.byKey(confirmDialogNoButtonKey));
    await tester.pumpAndSettle();
    await open(tester, theme: ThemeData(platform: TargetPlatform.iOS));

    expect(tester.widget<Semantics>(route).properties.label, isNull, reason: 'the question, not "Alert", names it');
    handle.dispose();
  });
}
