import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/session_status/session_status.dart';
import 'package:webtrit_phone/features/user_info/user_info.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/theme/theme.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import '../helpers/look.dart';

class _MockUserInfoCubit extends MockCubit<UserInfoState> implements UserInfoCubit {}

class _MockSessionStatusCubit extends MockCubit<SessionStatusState> implements SessionStatusCubit {}

const _roundLogo =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<circle cx="24" cy="24" r="24" fill="#F5841F"/>'
    '<path d="M16 14h6l2 6-3 2c1.5 3 3.5 5 6.5 6.5l2-3 6 2v6c-12 1-20-7-19.5-19.5z" fill="#fff"/></svg>';

String _wordmark(String text) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${64 + text.length * 11} 48">'
    '<circle cx="24" cy="24" r="20" fill="#F5841F"/>'
    '<path d="M18 16h5l1.5 5-2.5 1.6c1.2 2.5 3 4.2 5.4 5.4l1.6-2.5 5 1.5v5c-10 .8-16.6-5.8-16-16z" fill="#fff"/>'
    '<rect x="54" y="14" width="${text.length * 11}" height="20" rx="4" fill="#123752"/></svg>';

const _wideWordmark =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 48">'
    '<circle cx="24" cy="24" r="20" fill="#F5841F"/>'
    '<path d="M18 16h5l1.5 5-2.5 1.6c1.2 2.5 3 4.2 5.4 5.4l1.6-2.5 5 1.5v5c-10 .8-16.6-5.8-16-16z" fill="#fff"/>'
    '<rect x="54" y="14" width="140" height="20" rx="4" fill="#FFFFFF"/></svg>';

ThemeSvgAsset _svg(String source) => ThemeSvgAsset.fromUri('memory:${base64Encode(utf8.encode(source))}');

/// The presets drawn on the design canvas, as parameters.
final _presets = <String, AppBarLeadingStyle?>{
  'none': null,
  'round': AppBarLeadingStyle(
    picture: _svg(_roundLogo),
    width: 32,
    height: 32,
    margin: const EdgeInsets.only(left: 16, right: 10),
    borderRadius: BorderRadius.circular(16),
  ),
  'square-plate': AppBarLeadingStyle(
    picture: _svg(_roundLogo),
    width: 28,
    height: 28,
    padding: const EdgeInsets.all(4),
    margin: const EdgeInsets.only(left: 12, right: 10),
    borderRadius: BorderRadius.circular(10),
    backgroundColor: const Color(0xFFEEF3F6),
  ),
  'round-only': AppBarLeadingStyle(
    picture: _svg(_roundLogo),
    width: 40,
    height: 40,
    margin: const EdgeInsets.only(left: 16, right: 10),
    borderRadius: BorderRadius.circular(20),
    showTitle: false,
  ),
  'wordmark': AppBarLeadingStyle(
    picture: _svg(_wordmark('PortaPhone')),
    width: 160,
    height: 36,
    margin: const EdgeInsets.only(left: 12, right: 10),
    showTitle: false,
  ),
  'banner': AppBarLeadingStyle(
    picture: _svg(_wideWordmark),
    width: 150,
    height: 32,
    padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
    borderRadius: const BorderRadius.only(bottomRight: Radius.circular(20)),
    backgroundColor: const Color(0xFF123752),
    margin: const EdgeInsets.only(right: 8),
    showTitle: false,
  ),
  // Wider than a 320 dp screen can give it next to the bar's own controls.
  'too-wide': AppBarLeadingStyle(
    picture: _svg(_wordmark('PortaPhone Business Edition')),
    width: 300,
    height: 36,
    margin: const EdgeInsets.only(left: 12, right: 10),
    showTitle: false,
  ),
  // Taller than the bar.
  'too-tall': AppBarLeadingStyle(
    picture: _svg(_roundLogo),
    width: 64,
    height: 64,
    margin: const EdgeInsets.only(left: 16, right: 10),
    borderRadius: BorderRadius.circular(32),
  ),
};

void main() {
  setUpAll(() async {
    if (lookRequested) await loadRealFonts();
  });

  Future<void> pumpBar(
    WidgetTester tester, {
    required AppBarLeadingStyle? style,
    required SessionStatus status,
    double width = 360,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    double? toolbarHeight,
  }) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = Size(width * 2, 140 * 2);
    addTearDown(tester.view.reset);

    final userInfo = _MockUserInfoCubit();
    final session = _MockSessionStatusCubit();
    when(() => userInfo.state).thenReturn(const UserInfoState());
    when(() => session.state).thenReturn(SessionStatusState(status: status));

    await tester.pumpWidget(
      ThemeProvider(
        settings: const ThemeSettings(),
        lightDynamic: null,
        darkDynamic: null,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('en'),
          themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: MultiBlocProvider(
            providers: [
              BlocProvider<UserInfoCubit>.value(value: userInfo),
              BlocProvider<SessionStatusCubit>.value(value: session),
            ],
            child: AppBarParams(
              systemNotificationsEnabled: false,
              pullableCallDialogs: const [],
              child: Builder(
                builder: (context) {
                  final theme = Theme.of(context);
                  return Theme(
                    data: (style == null ? theme : theme.copyWith(extensions: [...theme.extensions.values, style]))
                        .copyWith(appBarTheme: theme.appBarTheme.copyWith(toolbarHeight: toolbarHeight)),
                    child: Builder(
                      builder: (context) => Scaffold(
                        appBar: MainAppBar(context: context, title: const Text('PortaPhone')),
                        body: const ColoredBox(color: Color(0x11000000), child: SizedBox.expand()),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    // The SVG decodes off the frame; give it a few.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    // Past the title's cross-fade between session states.
    await tester.pump(const Duration(seconds: 1));
  }

  const ready = SessionStatus(signalingStatus: CallStatus.ready);
  const connecting = SessionStatus(signalingStatus: CallStatus.inProgress);

  for (final entry in _presets.entries) {
    testWidgets('app bar leading ${entry.key}', skip: lookSkipReason != null, (tester) async {
      await pumpBar(tester, style: entry.value, status: ready);
      await lookAt('app_bar_leading/${entry.key}');
      await pumpBar(tester, style: entry.value, status: ready, width: 320);
      await lookAt('app_bar_leading/${entry.key}-320');
      await pumpBar(tester, style: entry.value, status: connecting);
      await lookAt('app_bar_leading/${entry.key}-connecting');
      await pumpBar(tester, style: entry.value, status: ready, textScale: 2);
      await lookAt('app_bar_leading/${entry.key}-text2x');
    });
  }
}
