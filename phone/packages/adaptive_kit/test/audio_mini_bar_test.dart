import 'package:flutter/rendering.dart' show RenderParagraph;

import 'dart:ui' show Tristate;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

void main() {
  const labels = AudioMiniBarLabels(
    region: 'Now playing',
    play: 'Play',
    pause: 'Pause',
    close: 'Stop and close',
    speed: 'Playback speed',
    loudspeaker: 'Speaker',
  );

  Widget wrap(Widget bar) => MaterialApp(
    home: Scaffold(
      body: Align(alignment: Alignment.bottomCenter, child: bar),
    ),
  );

  AudioMiniBar bar({
    bool playing = true,
    String title = 'Stand 555011',
    String? subtitle = 'Voicemail',
    Duration position = const Duration(seconds: 25),
    Duration? duration = const Duration(seconds: 67),
    VoidCallback? onPlayPause,
    VoidCallback? onClose,
    bool loudspeaker = false,
    VoidCallback? onSpeed,
    VoidCallback? onLoudspeaker,
    bool noLoudspeaker = false,
    bool loading = false,
  }) => AudioMiniBar(
    title: title,
    subtitle: subtitle,
    playing: playing,
    position: position,
    duration: duration,
    labels: labels,
    onPlayPause: onPlayPause ?? () {},
    onClose: onClose ?? () {},
    speed: '1.5x',
    onSpeed: onSpeed ?? () {},
    loudspeaker: loudspeaker,
    onLoudspeaker: noLoudspeaker ? null : onLoudspeaker ?? () {},
    loading: loading,
  );

  testWidgets('says what plays, how far it has got and of how long', (tester) async {
    await tester.pumpWidget(wrap(bar()));

    expect(find.text('Stand 555011'), findsOneWidget);
    expect(find.text('Voicemail \u00B7 '), findsOneWidget);
    expect(find.text('0:25 / 1:07'), findsOneWidget);
    final line = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(line.value, closeTo(25 / 67, 0.001));
  });

  testWidgets('a clip on its way keeps the bar up with a running line and play waiting', (tester) async {
    var presses = 0;
    await tester.pumpWidget(
      wrap(bar(playing: false, position: Duration.zero, duration: null, loading: true, onPlayPause: () => presses++)),
    );

    expect(find.text('Stand 555011'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, isNull);
    await tester.tap(find.byTooltip('Play'));
    expect(presses, 0);
  });

  testWidgets('without a known length it shows the elapsed time alone', (tester) async {
    await tester.pumpWidget(wrap(bar(subtitle: null, duration: null)));

    expect(find.text('0:25'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0);
  });

  testWidgets('the button offers what the press does', (tester) async {
    await tester.pumpWidget(wrap(bar()));
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

    await tester.pumpWidget(wrap(bar(playing: false)));
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('a long subtitle gives way to the times', (tester) async {
    await tester.pumpWidget(
      // The test font draws every glyph as wide as it is tall, the times twice
      // as wide as on a phone: this is a narrow phone in it.
      wrap(SizedBox(width: 440, child: bar(subtitle: 'Voicemail · a date long enough to fill the whole row'))),
    );

    final times = tester.renderObject<RenderParagraph>(find.text('0:25 / 1:07'));
    expect(times.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader hears the times as spoken and no percentage', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrap(
        AudioMiniBar(
          title: 'Stand 555011',
          playing: true,
          position: const Duration(seconds: 25),
          duration: const Duration(seconds: 67),
          labels: labels,
          spokenTimes: '25 seconds of 1 minute 7 seconds',
          onPlayPause: () {},
          onClose: () {},
          speed: '1x',
          onSpeed: () {},
          loudspeaker: false,
          onLoudspeaker: () {},
        ),
      ),
    );

    final region = tester.getSemantics(find.bySemanticsLabel('Now playing'));
    expect(region.value, isEmpty);
    final text = tester.getSemantics(find.bySemanticsLabel(RegExp('^Stand 555011')));
    expect(text.label, contains('25 seconds of 1 minute 7 seconds'));
    expect(text.label, isNot(contains('0:25')));
    handle.dispose();
  });

  testWidgets('the speed says what it is, with the speed in use as its value', (tester) async {
    final semantics = tester.ensureSemantics();
    var presses = 0;
    await tester.pumpWidget(wrap(bar(onSpeed: () => presses++)));

    final speed = find.text('1.5x');
    final node = tester.getSemantics(speed);
    expect(node.label, 'Playback speed');
    expect(node.value, '1.5x');
    expect(node.flagsCollection.isButton, isTrue);
    expect(tester.getSize(find.byType(TextButton)).height, greaterThanOrEqualTo(kMinInteractiveDimension));
    await tester.tap(speed);
    expect(presses, 1);
    semantics.dispose();
  });

  testWidgets('with nowhere else to hear the clip there is no loudspeaker switch', (tester) async {
    await tester.pumpWidget(wrap(bar(noLoudspeaker: true)));

    expect(find.byTooltip('Speaker'), findsNothing);
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.text('1.5x'), findsOneWidget);
  });

  testWidgets('the loudspeaker is a switch that says whether it is on', (tester) async {
    final semantics = tester.ensureSemantics();
    var presses = 0;
    await tester.pumpWidget(wrap(bar(loudspeaker: true, onLoudspeaker: () => presses++)));

    final speaker = find.byTooltip('Speaker');
    expect(tester.getSemantics(speaker).flagsCollection.isToggled, Tristate.isTrue);
    await tester.tap(speaker);
    expect(presses, 1);

    await tester.pumpWidget(wrap(bar()));
    expect(tester.getSemantics(find.byTooltip('Speaker')).flagsCollection.isToggled, Tristate.isFalse);
    semantics.dispose();
  });

  group('a narrow phone at a large text size', () {
    // The test font draws every glyph as wide as it is tall, wider than any
    // phone's, and times of a long call recording.
    Widget narrow(double width, double scale, Widget bar) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 800), textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: width, child: bar),
          ),
        ),
      ),
    );
    final long = bar(
      title: 'A name long enough to need far more than one line ' * 3,
      position: const Duration(minutes: 12, seconds: 25),
      duration: const Duration(minutes: 41, seconds: 7),
    );

    for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (360.0, 1.5), (412.0, 2.0)]) {
      testWidgets('$width dp at ${scale}x keeps one height and draws within the bar', (tester) async {
        await tester.pumpWidget(narrow(width, scale, long));

        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(AudioMiniBar)).height, AudioMiniBar.height);
      });
    }

    testWidgets('where the times do not fit the elapsed one is drawn, and all of it is heard', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        narrow(
          320,
          2,
          AudioMiniBar(
            title: 'Stand 555011',
            subtitle: 'Voicemail',
            playing: true,
            position: const Duration(minutes: 12, seconds: 25),
            duration: const Duration(minutes: 41, seconds: 7),
            labels: labels,
            spokenTimes: '12 minutes 25 seconds of 41 minutes 7 seconds',
            onPlayPause: () {},
            onClose: () {},
            speed: '1x',
            onSpeed: () {},
            loudspeaker: false,
            onLoudspeaker: () {},
          ),
        ),
      );

      expect(find.text('12:25'), findsOneWidget);
      expect(find.text('12:25 / 41:07'), findsNothing);
      final text = tester.getSemantics(find.bySemanticsLabel(RegExp('^Stand 555011')));
      expect(text.label, contains('Voicemail'));
      expect(text.label, contains('12 minutes 25 seconds of 41 minutes 7 seconds'));
      handle.dispose();
    });
  });

  testWidgets('every control takes a whole touch target, on a desktop browser too', (tester) async {
    for (final platform in [TargetPlatform.android, TargetPlatform.macOS]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: Scaffold(
            body: Align(alignment: Alignment.bottomCenter, child: bar()),
          ),
        ),
      );
      for (final control in [find.byType(TextButton), for (var i = 0; i < 3; i++) find.byType(IconButton).at(i)]) {
        final size = tester.getSize(control);
        expect(size.width, greaterThanOrEqualTo(kMinInteractiveDimension), reason: '$platform');
        expect(size.height, greaterThanOrEqualTo(kMinInteractiveDimension), reason: '$platform');
      }
    }
  });
}
