import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/features/main/widgets/now_playing_app_bar.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/services/audio_playback/audio_playback_service.dart';
import 'package:webtrit_phone/widgets/page_app_bar.dart';
import 'package:webtrit_phone/widgets/session_app_bar.dart';

import '../../../helpers/stack_router.dart';

class _MockPlaybackService extends Mock implements AudioPlaybackService {}

class _MockAudioPlayer extends Mock implements AudioPlayer {}

void main() {
  late _MockPlaybackService service;
  late List<VoidCallback> listeners;

  setUp(() {
    listeners = [];
    service = _MockPlaybackService();
    final player = _MockAudioPlayer();
    when(() => service.addListener(any())).thenAnswer((call) => listeners.add(call.positionalArguments.first));
    when(() => service.removeListener(any())).thenReturn(null);
    when(() => service.player).thenReturn(player);
    when(() => player.positionStream).thenAnswer((_) => const Stream.empty());
    when(() => player.duration).thenReturn(const Duration(seconds: 30));
    when(() => service.activeId).thenReturn(null);
    when(() => service.error).thenReturn(null);
    when(() => service.hasPlayedOut).thenReturn(false);
    when(() => service.isLoading).thenReturn(false);
    when(() => service.isPlaying).thenReturn(true);
    when(() => service.activeCaption).thenReturn(const AudioClipCaption(title: 'Stand 555011'));
    when(() => service.speed).thenReturn(1);
    when(() => service.route).thenReturn(AudioPlaybackRoute.earpiece);
  });

  Future<void> play(WidgetTester tester, {required bool playing}) async {
    when(() => service.activeId).thenReturn(playing ? 'vm1' : null);
    for (final listener in List.of(listeners)) {
      listener();
    }
    await tester.pump();
  }

  const ownRows = [Text('own bottom')];

  var screenBuilds = 0;

  Widget screen({bool still = false, bool behind = false, List<Widget> own = const []}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: child!,
    ),
    locale: const Locale('en'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: withRootStackRouter(
      ChangeNotifierProvider<AudioPlaybackService>.value(
        value: service,
        child: NowPlayingStripHost(
          child: Builder(
            builder: (context) {
              screenBuilds++;
              return Scaffold(
                extendBodyBehindAppBar: behind,
                appBar: PageAppBar(title: const Text('Chat'), rows: own),
                body: Builder(
                  // A body under a translucent bar starts below it by the
                  // padding Scaffold hands it.
                  builder: (context) => Padding(
                    padding: EdgeInsets.only(top: behind ? MediaQuery.paddingOf(context).top : 0),
                    child: const Align(alignment: Alignment.topLeft, child: Text('body')),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  double top(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dy;

  testWidgets('a toolbar with nothing playing keeps its own height', (tester) async {
    await tester.pumpWidget(screen());
    final plain = tester.getSize(find.byType(AppBar)).height;

    expect(find.byType(AudioMiniBar), findsNothing);
    expect(plain, kToolbarHeight + tester.view.padding.top / tester.view.devicePixelRatio);
  });

  testWidgets('the player opens under the title by degrees and pushes the screen down', (tester) async {
    await tester.pumpWidget(screen());
    final closed = top(tester, 'body');

    await play(tester, playing: true);
    await tester.pump(AudioMiniBar.openDuration ~/ 3);
    final midway = top(tester, 'body');
    await tester.pumpAndSettle();
    final open = top(tester, 'body');

    expect(open - closed, AudioMiniBar.height);
    expect(midway, allOf(greaterThan(closed), lessThan(open)));
    expect(find.byType(AudioMiniBar), findsOneWidget);
    expect(top(tester, 'Stand 555011'), greaterThan(top(tester, 'Chat')));
  });

  testWidgets('and closes by degrees once nothing is left to show', (tester) async {
    await tester.pumpWidget(screen());
    final closed = top(tester, 'body');
    await play(tester, playing: true);
    await tester.pumpAndSettle();
    final open = top(tester, 'body');

    await play(tester, playing: false);
    await tester.pump(AudioMiniBar.openDuration ~/ 3);
    final midway = top(tester, 'body');
    await tester.pumpAndSettle();

    expect(midway, allOf(greaterThan(closed), lessThan(open)));
    expect(top(tester, 'body'), closed);
  });

  testWidgets('the player sits under the screen\'s own rows, next to the content', (tester) async {
    await tester.pumpWidget(screen(own: ownRows));
    await play(tester, playing: true);
    await tester.pumpAndSettle();

    final player = tester.getRect(find.byType(AudioMiniBar));
    expect(tester.getBottomLeft(find.text('own bottom')).dy, lessThanOrEqualTo(player.top));
    expect(top(tester, 'body'), greaterThanOrEqualTo(player.bottom));
  });

  testWidgets('at once when the system asks for no animations', (tester) async {
    await tester.pumpWidget(screen(still: true));
    final closed = top(tester, 'body');
    await play(tester, playing: true);
    await tester.pump();

    expect(top(tester, 'body') - closed, AudioMiniBar.height);
  });

  testWidgets('the screen does not build again as the player opens, its body follows the bar', (tester) async {
    await tester.pumpWidget(screen());
    final builds = screenBuilds;
    final closed = top(tester, 'body');

    await play(tester, playing: true);
    await tester.pumpAndSettle();

    expect(screenBuilds, builds);
    expect(top(tester, 'body') - closed, AudioMiniBar.height);
  });

  testWidgets('a body under the translucent bar is handed the bar with the player as its padding', (tester) async {
    await tester.pumpWidget(screen(behind: true, own: ownRows));
    await play(tester, playing: true);
    await tester.pumpAndSettle();

    expect(top(tester, 'body'), tester.getRect(find.byType(AudioMiniBar)).bottom);
  });

  testWidgets('a screen with no player in its session has a plain bar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: withRootStackRouter(
          Scaffold(
            appBar: const PageAppBar(title: Text('Chat'), rows: ownRows),
            body: const SizedBox(),
          ),
        ),
      ),
    );

    expect(find.byType(AudioMiniBar), findsNothing);
    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight + SessionAppBar.rowHeight + SessionAppBar.rowGap);
  });
}
