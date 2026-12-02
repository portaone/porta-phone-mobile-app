import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/features/login/login.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../../helpers/helpers.dart';
import '../../helpers/screen_presets.dart';
import 'login_harness.dart';

const _signUp = LoginDefaultModeAction(titleL10n: 'login_Button_signUpToDemoInstance', flavor: LoginFlavor.login);

final _partner = LoginEmbeddedModeButton(
  titleL10n: 'Partner sign-up',
  flavor: LoginFlavor.embedded,
  customLoginFeature: EmbeddedData(
    id: 'partner',
    uri: Uri.parse('https://example.com/a'),
    reconnectStrategy: ReconnectStrategy.softReload,
  ),
);

// A brand's dialing note, as one ships it in place of a greeting.
const _note =
    'NOTE: To make an Xphone-to-Xphone call, start dialing with 234. To make an Xphone to regular network '
    'call, start dialing with 0. To top up your account, change password, or roam for international calling, '
    'use Command App.';

/// The landing with the way in first: the shipped theme's style with the
/// arrangement asked for, as a brand's theme would set it.
void main() {
  late LoginHarness harness;

  setUp(() => harness = LoginHarness());

  // A branded build: its core is fixed, so the landing has no custom sign-in.
  setUp(() => EnvironmentConfig.applyOverrides({EnvironmentConfig.CORE_URL__NAME: 'https://core.example.com'}));

  tearDown(() async {
    EnvironmentConfig.clearOverrides();
    await harness.release();
  });

  Widget landing({
    List<LoginModeAction> launchButtons = const [_signUp],
    String? greeting = 'WebTrit',
    LoginModeSelectWatchLayout layout = LoginModeSelectWatchLayout.actionFirst,
    LoginModeSelectWatchAlignment? alignment,
    LoginModeSelectScreenStyle Function(LoginModeSelectScreenStyle style)? restyle,
  }) {
    return harness.wrap(
      Builder(
        builder: (context) {
          final shipped = Theme.of(context).extension<LoginModeSelectScreenStyles>()!.primary!;
          return LoginModeSelectScreen(
            appGreetingL10n: greeting,
            launchButtons: launchButtons,
            style: (restyle ?? (style) => style)(
              shipped.copyWith(watchLayout: layout, watchActionAlignment: alignment),
            ),
          );
        },
      ),
    );
  }

  Finder noteText() => find.byWidgetPredicate((widget) => widget is Text && widget.data == _note);

  Rect signUp(WidgetTester tester) => tester.getRect(find.byKey(loginModeScreenSignUpButtonKey));

  /// Where a column the face holds rests: the face less the list's bottom
  /// padding.
  double restLine(WidgetTester tester, ScreenPreset preset) {
    return preset.size.height - tester.element(find.byType(WatchScrollList)).watchListPadding().bottom;
  }

  group('one way in', () {
    for (final preset in allScreenPresets) {
      testWidgets('the landing fits on $preset', (tester) async {
        preset.apply(tester);

        expect(await pumpCollectingOverflows(tester, landing()), isEmpty);
      });
    }

    for (final preset in watchPresets) {
      testWidgets('on $preset the button sits under the logo, the greeting under it', (tester) async {
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, landing(greeting: _note)), isEmpty);

        expect(find.byType(WatchEdgeButton), findsNothing);
        final logo = tester.getRect(find.byType(WatchLogo));
        final button = signUp(tester);
        final note = tester.getRect(noteText());
        expect(logo.bottom, lessThanOrEqualTo(button.top));
        expect(button.bottom, lessThanOrEqualTo(note.top));
        expect(button.bottom, lessThanOrEqualTo(preset.size.height), reason: 'the way in is on the face at rest');
        expect(button.height, greaterThanOrEqualTo(kMinInteractiveDimension - 0.01));
        expect(button.width, greaterThan(preset.size.width * 0.6), reason: 'a pill across the face');
      });

      testWidgets('on $preset a greeting that fits sits with the button on the bottom', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing());

        final logo = tester.getRect(find.byType(WatchLogo));
        final button = signUp(tester);
        final text = tester.getRect(find.text('WebTrit'));
        expect(button.top - logo.bottom, greaterThan(text.top - button.bottom), reason: 'the spare room is above');
        expect(text.bottom, lessThanOrEqualTo(restLine(tester, preset) + 0.01));
        expect(text.bottom, greaterThan(restLine(tester, preset) - 12), reason: 'down at the bottom of the face');
      });

      testWidgets('on $preset without a greeting the button sits on the bottom', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing(greeting: null));

        expect(find.byType(WatchEdgeButton), findsNothing);
        expect(signUp(tester).bottom, moreOrLessEquals(restLine(tester, preset), epsilon: 0.01));
      });

      testWidgets('on $preset aligned to the top, a greeting that fits sits right under the logo', (tester) async {
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, landing(alignment: LoginModeSelectWatchAlignment.top)), isEmpty);

        final logo = tester.getRect(find.byType(WatchLogo));
        final button = signUp(tester);
        final text = tester.getRect(find.text('WebTrit'));
        expect(button.top - logo.bottom, lessThan(12), reason: 'the gap under the logo, nothing more');
        expect(text.top, greaterThan(button.bottom));
        expect(text.bottom, lessThan(preset.size.height * 0.85), reason: 'the spare room is below');
      });

      testWidgets('on $preset aligned to the top, without a greeting the button sits under the logo', (tester) async {
        preset.apply(tester);
        expect(
          await pumpCollectingOverflows(tester, landing(greeting: null, alignment: LoginModeSelectWatchAlignment.top)),
          isEmpty,
        );

        final logo = tester.getRect(find.byType(WatchLogo));
        expect(signUp(tester).top - logo.bottom, lessThan(12));
      });

      testWidgets('on $preset the greeting is set as text, whole, with no way on', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing());

        final text = tester.widget<Text>(find.text('WebTrit'));
        expect(text.style?.fontSize, 13);
        expect(text.maxLines, isNull);
        expect(find.byIcon(Icons.chevron_right), findsNothing);
      });

      testWidgets('on $preset the button is the sign-up anchor automation finds', (tester) async {
        final handle = tester.ensureSemantics();
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing(greeting: _note));

        expect(find.bySemanticsIdentifier(loginModeScreenId), findsOneWidget);
        expectTapTargetSemantics(
          tester,
          find.bySemanticsIdentifier(loginModeScreenSignUpButtonId),
          label: 'Sign up / sign in',
          identifier: loginModeScreenSignUpButtonId,
        );
        handle.dispose();
      });

      testWidgets('on $preset a doubled font scale keeps the button whole above the greeting', (tester) async {
        preset.apply(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        expect(await pumpCollectingOverflows(tester, landing(greeting: _note)), isEmpty);
        expect(signUp(tester).bottom, lessThanOrEqualTo(tester.getRect(noteText()).top));
        expect(signUp(tester).height, greaterThanOrEqualTo(kMinInteractiveDimension - 0.01));
      });
    }

    // The faces that do not hold the note under the button.
    for (final preset in watchPresets.where((preset) => preset.size.width < 300)) {
      testWidgets('on $preset a long note runs under the face and scrolls into view whole', (tester) async {
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, landing(greeting: _note)), isEmpty);

        final text = tester.widget<Text>(noteText());
        expect(text.maxLines, isNull, reason: 'not cut');
        expect(find.byIcon(Icons.chevron_right), findsNothing);
        expect(tester.getRect(noteText()).bottom, greaterThan(preset.size.height));

        await tester.drag(find.byType(WatchScrollList), const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.getRect(noteText()).bottom, moreOrLessEquals(restLine(tester, preset), epsilon: 0.01));
      });

      testWidgets('on $preset a note that scrolls starts the same either way', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing(greeting: _note));
        final bottom = signUp(tester);

        await pumpCollectingOverflows(tester, landing(greeting: _note, alignment: LoginModeSelectWatchAlignment.top));
        expect(signUp(tester), bottom);
      });
    }

    for (final preset in [...handsetPresets, ...largePresets]) {
      testWidgets('on $preset the phone arrangement is kept', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing());

        expect(find.byType(WatchLogo), findsNothing);
        expect(find.byType(AppBar), findsOneWidget);
      });
    }
  });

  group('the brand first, asked for by name', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset the button fills the bottom of the face', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing(layout: LoginModeSelectWatchLayout.brandFirst));

        expect(find.byType(WatchEdgeButton), findsOneWidget);
        expect(signUp(tester).bottom, closeTo(preset.size.height, 6));
      });
    }
  });

  group('several ways in', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset the buttons come first and the greeting scrolls under them', (tester) async {
        preset.apply(tester);
        expect(
          await pumpCollectingOverflows(tester, landing(launchButtons: [_signUp, _partner], greeting: _note)),
          isEmpty,
        );

        final first = signUp(tester);
        expect(first.top, lessThan(preset.size.height / 2), reason: 'the first way in is where the eye lands');

        // In the list's order, the greeting after the last way in.
        final note = noteText();
        final partner = find.widgetWithText(ElevatedButton, 'Partner sign-up');
        expect(tester.getRect(partner).bottom, lessThanOrEqualTo(tester.getRect(note).top));

        await tester.scrollUntilVisible(note, 40);
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(note).maxLines, isNull, reason: 'read whole as the list scrolls');
      });
    }
  });

  group('a demo build', () {
    setUp(EnvironmentConfig.clearOverrides);

    for (final preset in watchPresets) {
      testWidgets('on $preset the custom sign-in follows the way in', (tester) async {
        preset.apply(tester);

        expect(await pumpCollectingOverflows(tester, landing()), isEmpty);
        expect(harness.cubit.isDemoModeEnabled, isTrue);

        final custom = find.byKey(loginModeScreenUrlButtonKey);
        await tester.scrollUntilVisible(custom, 40);
        await tester.pumpAndSettle();
        expect(signUp(tester).bottom, lessThanOrEqualTo(tester.getRect(custom).top));
      });
    }
  });

  group('the watch logo render', () {
    for (final preset in watchPresets) {
      testWidgets('on $preset the scale, padding and alignment reach the logo', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing());
        final plain = tester.getRect(find.byType(FittedBox).first);

        expect(
          await pumpCollectingOverflows(
            tester,
            landing(
              restyle: (style) => style.copyWith(
                watchLogoScale: 1.5,
                watchLogoPadding: const EdgeInsets.only(top: 10),
                watchLogoAlignment: Alignment.centerLeft,
              ),
            ),
          ),
          isEmpty,
        );
        final styled = tester.getRect(find.byType(FittedBox).first);

        expect(styled.height, closeTo(plain.height * 1.5, 0.5), reason: 'scaled from its own height');
        expect(styled.top, closeTo(plain.top + 10, 0.5), reason: 'the padding above it');
        expect(styled.left, lessThan(plain.left), reason: 'moved to the left of the face');
      });

      testWidgets('on $preset a set scale grows the logo to its height, whatever the picture\'s own', (tester) async {
        preset.apply(tester);
        expect(
          await pumpCollectingOverflows(tester, landing(restyle: (style) => style.copyWith(watchLogoScale: 2))),
          isEmpty,
        );

        final logo = find.descendant(of: find.byType(WatchLogo), matching: find.byType(FittedBox)).first;
        expect(tester.getSize(logo).height, 28.0 * 2, reason: 'twice the logo height over the button');
      });

      testWidgets('on $preset a logo with more room than the face has scrolls, the way in reached under it', (
        tester,
      ) async {
        preset.apply(tester);
        expect(
          await pumpCollectingOverflows(
            tester,
            landing(
              greeting: _note,
              restyle: (style) =>
                  style.copyWith(watchLogoScale: 2, watchLogoPadding: const EdgeInsets.symmetric(vertical: 60)),
            ),
          ),
          isEmpty,
        );

        await tester.scrollUntilVisible(find.byKey(loginModeScreenSignUpButtonKey), 40);
        await tester.pumpAndSettle();
        expect(signUp(tester).height, greaterThanOrEqualTo(kMinInteractiveDimension - 0.01));
        expect(signUp(tester).bottom, lessThanOrEqualTo(preset.size.height));
      });

      testWidgets('on $preset a logo placed to a side stays on the face', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(
          tester,
          landing(restyle: (style) => style.copyWith(watchLogoAlignment: Alignment.centerLeft)),
        );

        final logo = tester.getRect(
          find.descendant(of: find.byType(WatchLogo), matching: find.byType(FittedBox)).first,
        );
        if (preset.size.width == preset.size.height) {
          final radius = preset.size.width / 2;
          final center = Offset(radius, radius);
          expect((logo.topLeft - center).distance, lessThanOrEqualTo(radius), reason: 'its corner inside the circle');
        } else {
          expect(logo.left, greaterThanOrEqualTo(0));
        }
      });

      testWidgets('on $preset a negative padding counts as none', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing());
        final plain = tester.getRect(find.byType(WatchLogo));

        expect(
          await pumpCollectingOverflows(
            tester,
            landing(restyle: (style) => style.copyWith(watchLogoPadding: const EdgeInsets.only(top: -10))),
          ),
          isEmpty,
        );
        expect(tester.getRect(find.byType(WatchLogo)), plain);
      });

      testWidgets('on $preset a scale past twice is kept at twice', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing(restyle: (style) => style.copyWith(watchLogoScale: 2)));
        final twice = tester.getRect(find.byType(FittedBox).first);

        await pumpCollectingOverflows(tester, landing(restyle: (style) => style.copyWith(watchLogoScale: 10)));
        expect(tester.getRect(find.byType(FittedBox).first), twice);
      });

      testWidgets('on $preset the brand-first landing takes them too', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing(layout: LoginModeSelectWatchLayout.brandFirst));
        final plain = tester.getRect(find.byType(WatchLogo));

        expect(
          await pumpCollectingOverflows(
            tester,
            landing(
              layout: LoginModeSelectWatchLayout.brandFirst,
              restyle: (style) => style.copyWith(watchLogoScale: 0.5),
            ),
          ),
          isEmpty,
        );
        expect(tester.getRect(find.byType(WatchLogo)).height, lessThan(plain.height));
      });
    }
  });

  group('a cap on the greeting\'s lines', () {
    LoginModeSelectScreenStyle Function(LoginModeSelectScreenStyle) cap(int lines) =>
        (style) => style.copyWith(watchGreetingMaxLines: lines);

    for (final preset in watchPresets) {
      testWidgets('on $preset a note past the cap is cut there with a way to the rest, read whole', (tester) async {
        final handle = tester.ensureSemantics();
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, landing(greeting: _note, restyle: cap(3))), isEmpty);

        expect(tester.widget<Text>(noteText()).maxLines, 3);
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
        expect(signUp(tester).bottom, lessThanOrEqualTo(tester.getRect(noteText()).top));
        expectTapTargetSemantics(
          tester,
          find.bySemanticsIdentifier(loginModeScreenGreetingId),
          label: _note,
          identifier: loginModeScreenGreetingId,
        );
        handle.dispose();
      });

      testWidgets('on $preset a greeting within the cap stays whole, with no way on', (tester) async {
        preset.apply(tester);
        expect(await pumpCollectingOverflows(tester, landing(restyle: cap(3))), isEmpty);

        expect(tester.widget<Text>(find.text('WebTrit')).maxLines, isNull);
        expect(find.byIcon(Icons.chevron_right), findsNothing);
      });

      testWidgets('on $preset a cap below one is no cap', (tester) async {
        preset.apply(tester);
        await pumpCollectingOverflows(tester, landing(greeting: _note, restyle: cap(0)));

        expect(tester.widget<Text>(noteText()).maxLines, isNull);
        expect(find.byIcon(Icons.chevron_right), findsNothing);
      });

      testWidgets('on $preset the brand-first landing shows no more lines than the cap', (tester) async {
        preset.apply(tester);
        expect(
          await pumpCollectingOverflows(
            tester,
            landing(greeting: _note, layout: LoginModeSelectWatchLayout.brandFirst, restyle: cap(2)),
          ),
          isEmpty,
        );

        expect(tester.widget<Text>(noteText()).maxLines, lessThanOrEqualTo(2));
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      });

      testWidgets('on $preset several ways in keep the cap too', (tester) async {
        preset.apply(tester);
        expect(
          await pumpCollectingOverflows(
            tester,
            landing(launchButtons: [_signUp, _partner], greeting: _note, restyle: cap(2)),
          ),
          isEmpty,
        );

        expect(tester.widget<Text>(noteText()).maxLines, 2);
      });
    }
  });
}
