import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/services/audio_playback/audio_playback_service.dart';
import 'package:webtrit_phone/features/voicemail/models/voicemail_screen_context.dart';
import 'package:webtrit_phone/features/voicemail/widgets/audio_view.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

import '../../helpers/helpers.dart';

class _MockPlaybackService extends Mock implements AudioPlaybackService {}

class _MockScreenContext extends Mock implements VoicemailScreenContext {}

class _MockAudioPlayer extends Mock implements AudioPlayer {}

void main() {
  const path = 'https://example.test/voicemail.mp3';

  late _MockPlaybackService controller;
  late _MockScreenContext screenContext;

  setUpAll(() {
    registerFallbackValue(Uri.parse(path));
    registerFallbackValue(AudioPlaybackRoute.loudspeaker);
  });

  setUp(() {
    controller = _MockPlaybackService();
    when(() => controller.isLoading).thenReturn(false);
    when(() => controller.error).thenReturn(null);
    when(() => controller.isPlaying).thenReturn(false);
    when(() => controller.hasPlayedOut).thenReturn(false);
    when(() => controller.speed).thenReturn(1);
    when(() => controller.route).thenReturn(AudioPlaybackRoute.loudspeaker);
    when(() => controller.addListener(any())).thenReturn(null);
    when(() => controller.removeListener(any())).thenReturn(null);

    screenContext = _MockScreenContext();
    when(() => screenContext.mediaHeaders).thenReturn(const {});
    when(() => screenContext.mediaCacheBasePath).thenReturn('/tmp/vm-cache');
  });

  Widget wrap({Duration? length}) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MultiProvider(
          providers: [
            ChangeNotifierProvider<AudioPlaybackService>.value(value: controller),
            Provider<VoicemailScreenContext>.value(value: screenContext),
          ],
          child: AudioView(path: path, length: length),
        ),
      ),
    );
  }

  AudioPlayer stubPlayer({required bool playing, Duration? at}) {
    final player = _MockAudioPlayer();
    when(() => player.positionStream)
        .thenAnswer((_) => at == null ? const Stream<Duration>.empty() : Stream<Duration>.value(at));
    when(() => player.duration).thenReturn(const Duration(seconds: 30));
    when(() => player.playing).thenReturn(playing);
    return player;
  }

  testWidgets('the idle play button is named and starts playback through semantics', (tester) async {
    final handle = tester.ensureSemantics();

    when(() => controller.activeId).thenReturn(null);
    when(
      () => controller.play(
        id: any(named: 'id'),
        uri: any(named: 'uri'),
        headers: any(named: 'headers'),
        cacheBasePath: any(named: 'cacheBasePath'),
        cacheKey: any(named: 'cacheKey'),
        isLocal: any(named: 'isLocal'),
      ),
    ).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());

    final finder = find.bySemanticsIdentifier(voicemailPlaybackId);
    expectTapTargetSemantics(tester, finder, label: 'Play', identifier: voicemailPlaybackId, isButton: true);

    await tapViaSemantics(tester, finder);
    verify(
      () => controller.play(
        id: any(named: 'id'),
        uri: any(named: 'uri'),
        headers: any(named: 'headers'),
        cacheBasePath: any(named: 'cacheBasePath'),
        cacheKey: any(named: 'cacheKey'),
        isLocal: any(named: 'isLocal'),
      ),
    ).called(1);

    handle.dispose();
  });

  testWidgets('while playing, the same button is named "Pause", keeps its id and pauses through semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();

    // Build the mock before stubbing: mocktail forbids `when` inside a stub.
    final player = stubPlayer(playing: true);
    when(() => controller.activeId).thenReturn(path);
    when(() => controller.player).thenReturn(player);
    when(() => controller.isPlaying).thenReturn(true);
    when(() => controller.pause()).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());

    final finder = find.bySemanticsIdentifier(voicemailPlaybackId);
    expectTapTargetSemantics(tester, finder, label: 'Pause', identifier: voicemailPlaybackId, isButton: true);

    await tapViaSemantics(tester, finder);
    verify(() => controller.pause()).called(1);

    handle.dispose();
  });

  testWidgets('a paused message offers Play again and resumes through semantics', (tester) async {
    final handle = tester.ensureSemantics();

    final player = stubPlayer(playing: false);
    when(() => controller.activeId).thenReturn(path);
    when(() => controller.player).thenReturn(player);
    when(() => controller.isPlaying).thenReturn(false);
    when(
      () => controller.play(
        id: any(named: 'id'),
        uri: any(named: 'uri'),
        headers: any(named: 'headers'),
        cacheBasePath: any(named: 'cacheBasePath'),
        cacheKey: any(named: 'cacheKey'),
        isLocal: any(named: 'isLocal'),
        caption: any(named: 'caption'),
      ),
    ).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());

    final finder = find.bySemanticsIdentifier(voicemailPlaybackId);
    expectTapTargetSemantics(tester, finder, label: 'Play', identifier: voicemailPlaybackId, isButton: true);

    // Through play(), which resumes the active clip and hands it to this
    // screen: it may have been paused on another one.
    await tapViaSemantics(tester, finder);
    verify(
      () => controller.play(
        id: any(named: 'id'),
        uri: any(named: 'uri'),
        headers: any(named: 'headers'),
        cacheBasePath: any(named: 'cacheBasePath'),
        cacheKey: any(named: 'cacheKey'),
        isLocal: any(named: 'isLocal'),
        caption: any(named: 'caption'),
      ),
    ).called(1);
    verifyNever(() => controller.resume());

    handle.dispose();
  });

  testWidgets('the loading state says what is happening instead of going silent', (tester) async {
    final handle = tester.ensureSemantics();

    when(() => controller.activeId).thenReturn(path);
    when(() => controller.isLoading).thenReturn(true);
    await tester.pumpWidget(wrap());

    // The button keeps its place and the focus while the message loads; it
    // says so, as a live region, so the press is not met with silence.
    expect(
      tester.getSemantics(find.bySemanticsIdentifier(voicemailPlaybackId)),
      isSemantics(label: 'Loading', identifier: voicemailPlaybackId, isLiveRegion: true, isButton: true),
    );

    handle.dispose();
  });

  testWidgets('a failed playback offers a named retry that works through semantics', (tester) async {
    final handle = tester.ensureSemantics();

    when(() => controller.activeId).thenReturn(path);
    when(() => controller.error).thenReturn(Exception('boom'));
    when(
      () => controller.play(
        id: any(named: 'id'),
        uri: any(named: 'uri'),
        headers: any(named: 'headers'),
        cacheBasePath: any(named: 'cacheBasePath'),
        cacheKey: any(named: 'cacheKey'),
        isLocal: any(named: 'isLocal'),
      ),
    ).thenAnswer((_) async {});
    await tester.pumpWidget(wrap());

    final finder = find.bySemanticsIdentifier(voicemailRetryId);
    expectTapTargetSemantics(tester, finder, label: 'Try again', identifier: voicemailRetryId, isButton: true);

    await tapViaSemantics(tester, finder);
    verify(
      () => controller.play(
        id: any(named: 'id'),
        uri: any(named: 'uri'),
        headers: any(named: 'headers'),
        cacheBasePath: any(named: 'cacheBasePath'),
        cacheKey: any(named: 'cacheKey'),
        isLocal: any(named: 'isLocal'),
      ),
    ).called(1);

    handle.dispose();
  });

  group('how long a message is', () {
    // The mailbox lists every message with its length. The player used to draw
    // 0:00 on both sides until the recording was loaded - that is, until after
    // the person had already chosen what to listen to - and a screen reader was
    // told no length at all.
    testWidgets('is shown before anybody presses play', (tester) async {
      when(() => controller.activeId).thenReturn(null);
      await tester.pumpWidget(wrap(length: const Duration(milliseconds: 10783)));

      // A message nobody is listening to shows its length alone.
      expect(find.text('0:00'), findsNothing);
      expect(find.text('0:10'), findsOneWidget);
    });

    testWidgets('is said in words, not as a time of day, and the idle slider still is no control', (tester) async {
      final handle = tester.ensureSemantics();

      when(() => controller.activeId).thenReturn(null);
      await tester.pumpWidget(wrap(length: const Duration(milliseconds: 10783)));

      expect(find.bySemanticsLabel(RegExp('10 seconds')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('0:10')), findsNothing);
      expect(find.semantics.byValue(RegExp('seconds')), findsNothing);

      handle.dispose();
    });

    testWidgets('a message listed without a length shows no time at all', (tester) async {
      // Neither 0:00 nor a dash: both would be a length the message does not
      // have.
      final handle = tester.ensureSemantics();

      when(() => controller.activeId).thenReturn(null);
      await tester.pumpWidget(wrap());

      expect(find.text('0:00'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('second')), findsNothing);
      expect(find.byType(AudioWaveform), findsOneWidget);

      handle.dispose();
    });

    testWidgets('once the recording is loaded its own length is shown, listed or not', (tester) async {
      final handle = tester.ensureSemantics();

      for (final listed in [const Duration(seconds: 4), null]) {
        final player = stubPlayer(playing: listed != null, at: const Duration(seconds: 12));
        when(() => controller.activeId).thenReturn(path);
        when(() => controller.player).thenReturn(player);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(length: listed));
        await tester.pump();

        expect(find.text('0:30'), findsOneWidget, reason: 'listed $listed');
        expect(find.bySemanticsLabel(RegExp('30 seconds')), findsOneWidget, reason: 'listed $listed');
        expect(find.bySemanticsLabel(RegExp('4 seconds')), findsNothing, reason: 'listed $listed');
      }

      handle.dispose();
    });

    testWidgets('the slider says how far into the message it is, in time', (tester) async {
      // It used to say a percentage, and the drawn 0:12 next to it was read as
      // twelve minutes past midnight.
      final handle = tester.ensureSemantics();

      final player = stubPlayer(playing: true, at: const Duration(seconds: 12));
      when(() => controller.activeId).thenReturn(path);
      when(() => controller.player).thenReturn(player);
      await tester.pumpWidget(wrap(length: const Duration(seconds: 30)));
      await tester.pump();

      expect(find.semantics.byValue('12 seconds of 30 seconds'), findsOne);
      expect(find.text('0:12'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('0:12')), findsNothing);

      handle.dispose();
    });
  });

  group('which variant a message is drawn in', () {
    // One message is active across the app; that one gets the full player,
    // the others stay compact rows with their length.
    testWidgets('the active message is full, with both times', (tester) async {
      final player = stubPlayer(playing: true, at: const Duration(seconds: 4));
      when(() => controller.activeId).thenReturn(path);
      when(() => controller.player).thenReturn(player);
      when(() => controller.isPlaying).thenReturn(true);
      await tester.pumpWidget(wrap(length: const Duration(seconds: 30)));
      await tester.pump();

      expect(tester.widget<AudioClip>(find.byType(AudioClip)).variant, AudioClipVariant.full);
      expect(find.text('0:04'), findsOneWidget);
      expect(find.text('0:30'), findsOneWidget);
    });

    testWidgets('a message another one plays over is compact and idle', (tester) async {
      when(() => controller.activeId).thenReturn('another');
      await tester.pumpWidget(wrap(length: const Duration(seconds: 21)));

      final clip = tester.widget<AudioClip>(find.byType(AudioClip));
      expect(clip.variant, AudioClipVariant.compact);
      expect(clip.status, AudioClipStatus.idle);
      expect(find.text('0:21'), findsOneWidget);
    });

    testWidgets('a message that played out offers to play again, from the start', (tester) async {
      final player = stubPlayer(playing: false);
      when(() => controller.activeId).thenReturn(path);
      when(() => controller.player).thenReturn(player);
      when(() => controller.hasPlayedOut).thenReturn(true);
      await tester.pumpWidget(wrap(length: const Duration(seconds: 30)));

      final clip = tester.widget<AudioClip>(find.byType(AudioClip));
      expect(clip.status, AudioClipStatus.ended);
      expect(find.bySemanticsLabel('Play again'), findsOneWidget);
      expect(find.text('0:00'), findsOneWidget);
    });

    testWidgets('a message played before shows its waveform, also when another one plays', (tester) async {
      when(() => controller.activeId).thenReturn('another');
      when(() => controller.peaksOf(path)).thenReturn([0.3, 1, 0.6]);
      await tester.pumpWidget(wrap(length: const Duration(seconds: 21)));

      final clip = tester.widget<AudioClip>(find.byType(AudioClip));
      expect(clip.peaks, [0.3, 1, 0.6]);
      verify(
        () => controller.loadPeaks(
          id: path,
          uri: any(named: 'uri'),
          cacheBasePath: any(named: 'cacheBasePath'),
          cacheKey: any(named: 'cacheKey'),
        ),
      ).called(greaterThan(0));
    });
  });
}
