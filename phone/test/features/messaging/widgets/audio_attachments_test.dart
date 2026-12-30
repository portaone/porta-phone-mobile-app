import 'dart:convert';
import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../../helpers/helpers.dart';
import '../attachments_fixtures.dart';

class _MockPlaybackController extends Mock implements AttachmentPlaybackController {}

void main() {
  late Directory root;
  late AttachmentsRepository cache;
  late _MockPlaybackController controller;

  final waveform = base64Encode(VoiceRecorder.waveformOf(const [0.2, 1, 0.4]));

  MessageAttachment voice({String status = 'ready'}) => MessageAttachment(
    id: 'v1',
    position: 0,
    kindName: 'voice',
    statusName: status,
    fileName: 'voice.m4a',
    durationMs: 12000,
    waveform: waveform,
  );

  const audio = MessageAttachment(
    id: 'a1',
    position: 0,
    kindName: 'audio',
    statusName: 'ready',
    fileName: 'song.mp3',
    durationMs: 185000,
    size: 2 * 1024 * 1024,
  );

  /// The file of the attachment [id] is on the device already.
  void onDevice(String id) => File('${root.path}/cache/$id')
    ..createSync(recursive: true)
    ..writeAsBytesSync([1]);

  /// The player holds the sound [id], [playing] or paused, [position] in.
  void holds(String id, {required bool playing, Duration position = Duration.zero, Duration? length}) {
    when(() => controller.activeId).thenReturn(id);
    when(() => controller.isPlaying).thenReturn(playing);
    when(() => controller.position).thenReturn(ValueNotifier(position));
    when(() => controller.duration).thenReturn(length);
  }

  setUpAll(() {
    registerFallbackValue(audio);
    registerFallbackValue(Duration.zero);
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('audio_attachments_test_');
    // A core that gives a link and then no file.
    cache = attachmentsRepositoryAt(
      '${root.path}/cache',
      links: (ids) async => {
        for (final id in ids)
          id: AttachmentLink(
            url: 'https://core.example/a/$id?token=t',
            thumbnailUrl: null,
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ),
      },
      httpClient: MockClient((request) async => http.Response('{}', 404)),
    );

    controller = _MockPlaybackController();
    when(() => controller.addListener(any())).thenReturn(null);
    when(() => controller.removeListener(any())).thenReturn(null);
    when(() => controller.activeId).thenReturn(null);
    when(() => controller.isPlaying).thenReturn(false);
    when(() => controller.isLoading).thenReturn(false);
    when(() => controller.error).thenReturn(null);
    when(() => controller.soundTaken).thenReturn(false);
    when(() => controller.position).thenReturn(ValueNotifier(Duration.zero));
    when(() => controller.duration).thenReturn(null);
    when(() => controller.speed).thenReturn(1.0);
    when(() => controller.cycleSpeed()).thenAnswer((_) async {});
    when(() => controller.play(any())).thenAnswer((_) async {});
    when(() => controller.pause()).thenAnswer((_) async {});
    when(() => controller.resume()).thenAnswer((_) async {});
  });

  tearDown(() {
    cache.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Widget wrap(Widget child) => MultiProvider(
    providers: [
      Provider<AttachmentsRepository>.value(value: cache),
      Provider<AttachmentsOutboxRepository>.value(value: _NoOutbox()),
      ChangeNotifierProvider<AttachmentPlaybackController>.value(value: controller),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    ),
  );

  group('a voice message', () {
    testWidgets('says what it is and how long, and offers to play it', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));

      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentVoiceId)),
        isSemantics(label: 'Voice message, 12 seconds', identifier: messageAttachmentVoiceId),
      );
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(messageAttachmentPlaybackId),
        label: 'Play',
        identifier: messageAttachmentPlaybackId,
        isButton: true,
      );
      // Its length is drawn, and its waveform is the one it came with.
      expect(find.text('0:12'), findsOneWidget);
      final bars = tester.widget<WaveformBars>(find.byType(WaveformBars));
      expect(bars.bars, VoiceRecorder.barsOf(waveform));
      expect(bars.played, 0);

      handle.dispose();
    });

    testWidgets('one that came without a waveform or a length is still a line to play', (tester) async {
      const bare = MessageAttachment(id: 'v2', position: 0, kindName: 'voice', statusName: 'ready');

      await tester.pumpWidget(wrap(const VoiceAttachmentView(attachment: bare)));

      expect(find.bySemanticsLabel('Voice message'), findsOneWidget);
      expect(tester.widget<WaveformBars>(find.byType(WaveformBars)).bars, hasLength(VoiceRecorder.waveformSize));
      expect(find.byType(AttachmentPlaybackButton), findsOneWidget);
    });

    testWidgets('a press hands it to the player of the conversation, on the device or not', (tester) async {
      final handle = tester.ensureSemantics();

      // Not on the device: the player reads it from its link, and nothing is
      // downloaded here first.
      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentPlaybackId));
      await tester.pump();

      verify(() => controller.play(voice())).called(1);
      expect(File('${root.path}/cache/v1').existsSync(), isFalse);

      onDevice('v1');
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentPlaybackId));
      await tester.pump();

      verify(() => controller.play(voice())).called(1);

      handle.dispose();
    });

    testWidgets('during a call its control is off: nothing is played', (tester) async {
      final handle = tester.ensureSemantics();
      when(() => controller.soundTaken).thenReturn(true);

      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));

      final control = tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentPlaybackId)).getSemanticsData();
      expect(control.hasAction(SemanticsAction.tap), isFalse);
      await tester.tap(find.byType(AttachmentPlaybackButton), warnIfMissed: false);
      await tester.pump();

      verifyNever(() => controller.play(any()));

      handle.dispose();
    });

    testWidgets('while it plays, the press pauses it and the played part is marked', (tester) async {
      final handle = tester.ensureSemantics();
      holds('v1', playing: true, position: const Duration(seconds: 6), length: const Duration(seconds: 12));

      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      await tester.pump();

      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(messageAttachmentPlaybackId),
        label: 'Pause',
        identifier: messageAttachmentPlaybackId,
        isButton: true,
      );
      expect(tester.widget<WaveformBars>(find.byType(WaveformBars)).played, closeTo(0.5, 0.001));
      expect(find.text('0:06'), findsOneWidget);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentPlaybackId));
      verify(() => controller.pause()).called(1);

      handle.dispose();
    });

    testWidgets('paused, or played to its end, the press goes on with the same sound', (tester) async {
      holds('v1', playing: false);

      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      await tester.pump();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentPlaybackId));

      verify(() => controller.resume()).called(1);
      verifyNever(() => controller.play(any()));
    });

    testWidgets('another sound playing leaves it as it stands', (tester) async {
      holds('a1', playing: true);

      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      await tester.pump();

      expect(tester.widget<AttachmentPlaybackButton>(find.byType(AttachmentPlaybackButton)).playing, isFalse);
      expect(tester.widget<WaveformBars>(find.byType(WaveformBars)).played, 0);
      expect(find.byType(AttachmentPlaybackSpeedButton), findsNothing);
    });

    testWidgets('while the player holds it, its speed is a control that steps to the next one', (tester) async {
      final handle = tester.ensureSemantics();
      holds('v1', playing: true, length: const Duration(seconds: 12));
      when(() => controller.speed).thenReturn(1.5);

      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      await tester.pump();

      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(messageAttachmentSpeedId),
        label: 'Playback speed',
        identifier: messageAttachmentSpeedId,
        isButton: true,
      );
      expect(
        tester.getSemantics(find.bySemanticsIdentifier(messageAttachmentSpeedId)).getSemanticsData().value,
        '1.5×',
      );
      expect(find.text('1.5×'), findsOneWidget);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentSpeedId));
      verify(() => controller.cycleSpeed()).called(1);

      handle.dispose();
    });

    testWidgets('idle, or after a failure, it shows no speed', (tester) async {
      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      expect(find.byType(AttachmentPlaybackSpeedButton), findsNothing);

      holds('v1', playing: false);
      when(() => controller.error).thenReturn(Exception('bad file'));
      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      await tester.pump();

      expect(find.byType(AttachmentPlaybackSpeedButton), findsNothing);
    });

    testWidgets('one the player could not read says so too', (tester) async {
      holds('v1', playing: false);
      when(() => controller.error).thenReturn(Exception('bad file'));

      await tester.pumpWidget(wrap(VoiceAttachmentView(attachment: voice())));
      await tester.pump();

      expect(find.text('The recording could not be played'), findsOneWidget);
    });
  });

  group('an audio file', () {
    testWidgets('shows its name, its length and its size, and offers to play it', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(wrap(const AudioAttachmentRow(attachment: audio)));

      expect(find.bySemanticsIdentifier(messageAttachmentAudioId), findsOneWidget);
      expect(find.text('song.mp3'), findsOneWidget);
      expect(find.text('3:05 · 2.0 MB'), findsOneWidget);
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(messageAttachmentPlaybackId),
        label: 'Play',
        identifier: messageAttachmentPlaybackId,
        isButton: true,
      );
      expect(find.byType(AttachmentAudioSlider), findsNothing);

      handle.dispose();
    });

    testWidgets('a press hands it to the player of the conversation', (tester) async {
      await tester.pumpWidget(wrap(const AudioAttachmentRow(attachment: audio)));
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachmentPlaybackId));
      await tester.pump();

      verify(() => controller.play(audio)).called(1);
    });

    testWidgets('while the player holds it, a slider moves through it', (tester) async {
      holds('a1', playing: true, position: const Duration(seconds: 30), length: const Duration(seconds: 185));
      when(() => controller.seek(any())).thenReturn(null);

      await tester.pumpWidget(wrap(const AudioAttachmentRow(attachment: audio)));
      await tester.pump();

      final slider = tester.widget<AttachmentAudioSlider>(find.byType(AttachmentAudioSlider));
      expect(slider.position, const Duration(seconds: 30));
      expect(slider.duration, const Duration(seconds: 185));

      slider.onSeek(const Duration(seconds: 90));
      verify(() => controller.seek(const Duration(seconds: 90))).called(1);

      // And its speed is beside it.
      await tester.tap(find.byType(AttachmentPlaybackSpeedButton));
      verify(() => controller.cycleSpeed()).called(1);
    });
  });

  group('in the bubble', () {
    testWidgets('a ready voice message and audio file are players; one not ready is a row that says so', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MessageAttachmentsView(
            attachments: [
              voice(),
              audio,
              voice(status: 'importing').copyWithId('v3'),
            ],
            onOpenMedia: (_) {},
          ),
        ),
      );

      expect(find.byType(VoiceAttachmentView), findsOneWidget);
      expect(find.byType(AudioAttachmentRow), findsOneWidget);
      expect(find.text('Getting the attachment'), findsOneWidget);
      expect(find.byType(AttachmentPlaybackButton), findsNWidgets(2));
    });

    testWidgets('an incoming sound the core is still fetching is a row, and its player once it is in', (tester) async {
      // Until the file is in, the core sends it as a file of no type: the
      // bubble is drawn anew from the update that brings its real kind.
      const fetching = MessageAttachment(id: 'v1', position: 0, kindName: 'file', statusName: 'importing');
      await tester.pumpWidget(wrap(MessageAttachmentsView(attachments: const [fetching], onOpenMedia: (_) {})));

      expect(find.text('Getting the attachment'), findsOneWidget);
      expect(find.byType(VoiceAttachmentView), findsNothing);

      await tester.pumpWidget(wrap(MessageAttachmentsView(attachments: [voice()], onOpenMedia: (_) {})));

      expect(find.text('Getting the attachment'), findsNothing);
      expect(find.byType(VoiceAttachmentView), findsOneWidget);
      expect(find.byType(AttachmentPlaybackButton), findsOneWidget);
    });

    testWidgets('a voice message still being sent is told by its kind and its length', (tester) async {
      final unsent = OutboxAttachment(
        id: 'f1',
        position: 0,
        kind: AttachmentKind.voice,
        fileName: 'voice.m4a',
        sourcePath: 'f1/source.m4a',
        durationMs: 12000,
        createdAt: DateTime(2026, 12, 17),
      );

      await tester.pumpWidget(wrap(OutboxAttachmentsView(files: [unsent])));

      expect(find.text('Voice message'), findsOneWidget);
      expect(find.text('0:12'), findsOneWidget);
      expect(find.text('voice.m4a'), findsNothing);
    });
  });
}

/// The outbox files are not read by what these tests show.
class _NoOutbox extends Mock implements AttachmentsOutboxRepository {}

extension on MessageAttachment {
  MessageAttachment copyWithId(String id) => MessageAttachment(
    id: id,
    position: position,
    kindName: kindName,
    statusName: statusName,
    fileName: fileName,
    durationMs: durationMs,
    waveform: waveform,
  );
}
