import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/main/widgets/now_playing_bar.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/services/audio_playback/audio_playback_service.dart';

class _MockPlaybackService extends Mock implements AudioPlaybackService {}

class _MockAudioPlayer extends Mock implements AudioPlayer {}

void main() {
  late _MockPlaybackService service;
  late _MockAudioPlayer player;

  setUpAll(() => registerFallbackValue(AudioPlaybackRoute.loudspeaker));

  setUp(() {
    service = _MockPlaybackService();
    player = _MockAudioPlayer();
    when(() => service.addListener(any())).thenReturn(null);
    when(() => service.removeListener(any())).thenReturn(null);
    when(() => service.player).thenReturn(player);
    when(() => player.positionStream).thenAnswer((_) => Stream.value(const Duration(seconds: 12)));
    when(() => player.duration).thenReturn(const Duration(seconds: 30));
    when(() => service.activeId).thenReturn('vm1');
    when(() => service.error).thenReturn(null);
    when(() => service.hasPlayedOut).thenReturn(false);
    when(() => service.isLoading).thenReturn(false);
    when(() => service.isPlaying).thenReturn(true);
    when(() => service.activeCaption).thenReturn(const AudioClipCaption(title: 'Stand 555011', subtitle: 'Voicemail'));
    when(() => service.speed).thenReturn(1);
    when(() => service.route).thenReturn(AudioPlaybackRoute.earpiece);
  });

  Widget wrap() => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ChangeNotifierProvider<AudioPlaybackService>.value(value: service, child: const NowPlayingBar()),
    ),
  );

  testWidgets('a clip that plays is in the bar', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pump();

    expect(find.byType(AudioMiniBar), findsOneWidget);
    expect(find.text('Stand 555011'), findsOneWidget);
    expect(find.text('Voicemail · '), findsOneWidget);
    expect(find.text('0:12 / 0:30'), findsOneWidget);
  });

  testWidgets('the bar holds the speed and the loudspeaker of the session', (tester) async {
    when(() => service.speed).thenReturn(1.5);
    when(() => service.route).thenReturn(AudioPlaybackRoute.loudspeaker);
    when(() => service.cycleSpeed()).thenAnswer((_) async {});
    when(() => service.setRoute(any())).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());
    await tester.pump();

    await tester.tap(find.text('1.5×'));
    verify(() => service.cycleSpeed()).called(1);

    await tester.tap(find.byTooltip('Speaker'));
    verify(() => service.setRoute(AudioPlaybackRoute.earpiece)).called(1);
  });

  group('no bar', () {
    final cases = <String, void Function()>{
      'with nothing active': () => when(() => service.activeId).thenReturn(null),
      'once the clip played out': () => when(() => service.hasPlayedOut).thenReturn(true),
      'when the clip failed': () => when(() => service.error).thenReturn(Exception('gone')),
    };
    for (final MapEntry(key: name, value: arrange) in cases.entries) {
      testWidgets(name, (tester) async {
        arrange();
        await tester.pumpWidget(wrap());

        expect(find.byType(AudioMiniBar), findsNothing);
      });
    }
  });

  testWidgets('a clip on its way keeps the bar up with its title', (tester) async {
    when(() => service.isLoading).thenReturn(true);
    when(() => service.isPlaying).thenReturn(false);
    when(() => service.activeCaption).thenReturn(const AudioClipCaption(title: 'Stand 555015'));
    await tester.pumpWidget(wrap());

    expect(find.text('Stand 555015'), findsOneWidget);
    expect(tester.widget<AudioMiniBar>(find.byType(AudioMiniBar)).loading, isTrue);
  });

  testWidgets('its button pauses what plays, its close stops the clip', (tester) async {
    when(() => service.pause()).thenAnswer((_) async {});
    when(() => service.stop()).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());
    await tester.pump();

    await tester.tap(find.bySemanticsIdentifier(nowPlayingPlayPauseId));
    verify(() => service.pause()).called(1);
    await tester.tap(find.bySemanticsIdentifier(nowPlayingCloseId));
    verify(() => service.stop()).called(1);
  });

  testWidgets('its button resumes a paused clip', (tester) async {
    when(() => service.isPlaying).thenReturn(false);
    when(() => service.resume()).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());
    await tester.pump();

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    verify(() => service.resume()).called(1);
  });
}
