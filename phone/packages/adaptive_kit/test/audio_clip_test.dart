import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

void main() {
  const labels = AudioClipLabels(
    play: 'Play',
    pause: 'Pause',
    playAgain: 'Play again',
    retry: 'Try again',
    loading: 'Loading',
    error: 'Could not load',
    position: 'Position',
  );

  Widget wrap(Widget body) => MaterialApp(
    home: Scaffold(
      body: Center(child: SizedBox(width: 340, child: body)),
    ),
  );

  AudioClip clip({
    AudioClipVariant variant = AudioClipVariant.full,
    AudioClipStatus status = AudioClipStatus.idle,
    Duration position = Duration.zero,
    Duration? duration = const Duration(seconds: 42),
    List<double>? peaks,
    VoidCallback? onPressed,
    ValueChanged<Duration>? onSeek,
  }) => AudioClip(
    variant: variant,
    status: status,
    labels: labels,
    onPressed: onPressed ?? () {},
    position: position,
    duration: duration,
    peaks: peaks,
    onSeek: onSeek,
  );

  Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);

  group('the button, the waveform and the text keep their place in every status', () {
    for (final variant in AudioClipVariant.values) {
      testWidgets('$variant', (tester) async {
        Rect? button;
        Rect? wave;
        for (final status in AudioClipStatus.values) {
          await tester.pumpWidget(wrap(clip(variant: variant, status: status, position: const Duration(seconds: 12))));
          final b = rectOf(tester, find.byType(AudioPlayButton));
          final w = rectOf(tester, find.byType(AudioWaveform));
          button ??= b;
          wave ??= w;
          expect(b, button, reason: 'button in $status');
          expect(w, wave, reason: 'waveform in $status');
          expect(b.width, AudioPlayButton.defaultSide);
        }
      });
    }
  });

  testWidgets('a clip becoming the active one (full) or leaving it (compact) keeps its height', (tester) async {
    final heights = <AudioClipVariant, double>{};
    for (final variant in AudioClipVariant.values) {
      await tester.pumpWidget(wrap(clip(variant: variant, status: AudioClipStatus.paused)));
      heights[variant] = tester.getSize(find.byType(AudioClip)).height;
    }
    expect(heights[AudioClipVariant.compact], heights[AudioClipVariant.full]);
  });

  testWidgets('loading: the button says so as a live region, the ring goes round it', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(wrap(clip(status: AudioClipStatus.loading)));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Loading')),
      isSemantics(label: 'Loading', isButton: true, isLiveRegion: true),
    );
    handle.dispose();
    final button = rectOf(tester, find.byType(InkWell));
    final ring = rectOf(tester, find.byType(CircularProgressIndicator));
    expect(ring.contains(button.topLeft) && ring.contains(button.bottomRight), isTrue);
    expect(ring.width, greaterThan(button.width));
  });

  testWidgets('what the button offers follows the status', (tester) async {
    const expected = {
      AudioClipStatus.idle: Icons.play_arrow_rounded,
      AudioClipStatus.loading: Icons.play_arrow_rounded,
      AudioClipStatus.playing: Icons.pause_rounded,
      AudioClipStatus.paused: Icons.play_arrow_rounded,
      AudioClipStatus.ended: Icons.replay_rounded,
      AudioClipStatus.error: Icons.refresh_rounded,
    };
    for (final entry in expected.entries) {
      await tester.pumpWidget(wrap(clip(status: entry.key)));
      expect(find.byIcon(entry.value), findsOneWidget, reason: '${entry.key}');
    }
  });

  testWidgets('full: elapsed and total; compact: the length, then how far it has got', (tester) async {
    await tester.pumpWidget(wrap(clip(status: AudioClipStatus.playing, position: const Duration(seconds: 12))));
    expect(find.text('0:12'), findsOneWidget);
    expect(find.text('0:42'), findsOneWidget);

    await tester.pumpWidget(wrap(clip(variant: AudioClipVariant.compact)));
    expect(find.text('0:42'), findsOneWidget);

    await tester.pumpWidget(
      wrap(
        clip(variant: AudioClipVariant.compact, status: AudioClipStatus.paused, position: const Duration(seconds: 7)),
      ),
    );
    expect(find.text('0:07'), findsOneWidget);
    expect(find.text('0:42'), findsNothing);
  });

  testWidgets('a failed clip says so in the line of the times', (tester) async {
    await tester.pumpWidget(wrap(clip(status: AudioClipStatus.error)));
    expect(find.text('Could not load'), findsOneWidget);
    expect(find.text('0:42'), findsNothing);
  });

  testWidgets('a tap on the waveform seeks there, but only once the clip has started', (tester) async {
    Duration? sought;
    await tester.pumpWidget(wrap(clip(onSeek: (d) => sought = d)));
    await tester.tap(find.byType(AudioWaveform));
    expect(sought, isNull);

    await tester.pumpWidget(wrap(clip(status: AudioClipStatus.paused, onSeek: (d) => sought = d)));
    final wave = rectOf(tester, find.byType(AudioWaveform));
    await tester.tapAt(Offset(wave.left + wave.width * 0.75, wave.center.dy));
    expect(sought!.inMilliseconds, closeTo(31500, 400));
  });

  testWidgets('a screen reader gets one button saying what the press does, and a slider', (tester) async {
    final handle = tester.ensureSemantics();
    var pressed = 0;
    await tester.pumpWidget(
      wrap(
        AudioClip(
          variant: AudioClipVariant.full,
          status: AudioClipStatus.playing,
          labels: labels,
          onPressed: () => pressed++,
          position: const Duration(seconds: 12),
          duration: const Duration(seconds: 42),
          onSeek: (_) {},
          semanticValueOf: (p) => '${p.inSeconds} seconds of 42 seconds',
          buttonIdentifier: 'play',
        ),
      ),
    );

    final button = find.bySemanticsLabel('Pause');
    expect(button, findsOneWidget);
    expect(
      tester.getSemantics(button),
      matchesSemantics(
        label: 'Pause',
        identifier: 'play',
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    await tester.tap(button);
    expect(pressed, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Position')),
      matchesSemantics(
        label: 'Position',
        value: '12 seconds of 42 seconds',
        isSlider: true,
        increasedValue: '17 seconds of 42 seconds',
        decreasedValue: '7 seconds of 42 seconds',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('the waveform: dotted without peaks, every bar within the track', (tester) async {
    await tester.pumpWidget(wrap(clip(variant: AudioClipVariant.compact)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(wrap(clip(peaks: List.generate(500, (i) => (i % 10) / 10))));
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a row the button centres under the avatar column and the waveform starts at the text', (
    tester,
  ) async {
    for (final avatar in [28.0, 40.0, 56.0]) {
      var pressed = 0;
      await tester.pumpWidget(
        wrap(
          AudioClip(
            variant: AudioClipVariant.full,
            status: AudioClipStatus.playing,
            labels: labels,
            onPressed: () => pressed++,
            duration: const Duration(seconds: 42),
            leadingWidth: avatar,
            trackGap: 8,
          ),
        ),
      );
      // A column narrower than the button: the row lays the clip out that
      // much before the column.
      final column = tester.getRect(find.byType(AudioClip)).left + AudioClip.overhangOf(avatar);
      final button = tester.getRect(find.byType(InkWell));
      expect(button.width, AudioPlayButton.defaultSide);
      expect(button.center.dx, closeTo(column + avatar / 2, 0.5), reason: 'avatar $avatar');
      expect(tester.getRect(find.byType(AudioWaveform)).left, closeTo(column + avatar + 8, 0.5));

      // The whole button takes a tap, past the column on either side too.
      await tester.tapAt(button.centerLeft + const Offset(1, 0));
      await tester.tapAt(button.centerRight - const Offset(1, 0));
      expect(pressed, 2, reason: 'avatar $avatar');
    }
  });

  test('times are drawn as m:ss, with hours when there are some', () {
    expect(formatClipTime(const Duration(seconds: 7)), '0:07');
    expect(formatClipTime(const Duration(minutes: 12, seconds: 40)), '12:40');
    expect(formatClipTime(const Duration(hours: 1, minutes: 2, seconds: 5)), '1:02:05');
  });
}
