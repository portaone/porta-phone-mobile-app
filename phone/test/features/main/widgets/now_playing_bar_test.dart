import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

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

  testWidgets('a bar that goes keeps drawing what it showed, out of reach, while its strip closes', (tester) async {
    final handle = tester.ensureSemantics();
    when(() => service.stop()).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());
    await tester.pump();

    when(() => service.activeId).thenReturn(null);
    when(() => service.activeCaption).thenReturn(null);
    for (final call in verify(() => service.addListener(captureAny())).captured) {
      (call as VoidCallback)();
    }
    await tester.pump();

    expect(find.text('Stand 555011'), findsOneWidget);
    expect(find.text('0:12 / 0:30'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Stand 555011')), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded), warnIfMissed: false);
    verifyNever(() => service.stop());
    handle.dispose();
  });
}
