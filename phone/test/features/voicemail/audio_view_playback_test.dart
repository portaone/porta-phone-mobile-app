import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/services/audio_playback/audio_playback_service.dart';
import 'package:webtrit_phone/features/voicemail/models/voicemail_screen_context.dart';
import 'package:webtrit_phone/features/voicemail/widgets/audio_view.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

class _MockPlaybackService extends Mock implements AudioPlaybackService {}

class _MockScreenContext extends Mock implements VoicemailScreenContext {}

class _MockAudioPlayer extends Mock implements AudioPlayer {}

void main() {
  const path = 'https://example.test/voicemail.mp3';

  late _MockPlaybackService service;
  late List<VoidCallback> listeners;

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    listeners = [];
    service = _MockPlaybackService();
    when(() => service.activeId).thenReturn(null);
    when(() => service.isLoading).thenReturn(false);
    when(() => service.error).thenReturn(null);
    when(() => service.isPlaying).thenReturn(false);
    when(() => service.hasPlayedOut).thenReturn(false);
    when(() => service.speed).thenReturn(1);
    when(() => service.route).thenReturn(AudioPlaybackRoute.loudspeaker);
    when(() => service.addListener(any())).thenAnswer((call) => listeners.add(call.positionalArguments.first));
    when(() => service.removeListener(any())).thenReturn(null);
    final player = _MockAudioPlayer();
    when(() => player.positionStream).thenAnswer((_) => const Stream<Duration>.empty());
    when(() => player.duration).thenReturn(const Duration(seconds: 30));
    when(() => service.player).thenReturn(player);
  });

  Future<void> tell(WidgetTester tester) async {
    for (final listener in List.of(listeners)) {
      listener();
    }
    await tester.pump();
  }

  testWidgets('a message that starts playing keeps its clip', (tester) async {
    final screenContext = _MockScreenContext();
    when(() => screenContext.mediaHeaders).thenReturn(const {});
    when(() => screenContext.mediaCacheBasePath).thenReturn('/tmp/vm-cache');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MultiProvider(
            providers: [
              ChangeNotifierProvider<AudioPlaybackService>.value(value: service),
              Provider<VoicemailScreenContext>.value(value: screenContext),
            ],
            child: const AudioView(path: path, length: Duration(seconds: 30)),
          ),
        ),
      ),
    );
    final clip = tester.element(find.byType(AudioClip));

    when(() => service.activeId).thenReturn(path);
    when(() => service.isLoading).thenReturn(true);
    await tell(tester);
    await tester.pump(const Duration(milliseconds: 20));

    when(() => service.isLoading).thenReturn(false);
    when(() => service.isPlaying).thenReturn(true);
    await tell(tester);
    expect(tester.element(find.byType(AudioClip)), same(clip), reason: 'the clip is not made anew');
  });
}
