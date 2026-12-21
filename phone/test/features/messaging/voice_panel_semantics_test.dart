import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_bar.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_controller.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/voice_panel.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../helpers/helpers.dart';
import 'attachments_fixtures.dart';

/// Stands for the microphone: it records nothing, runs as long as the test
/// says and is as loud as the test says.
class _FakeRecorder implements VoiceRecorder {
  Object? startFailure;
  File? target;
  int stops = 0;
  int cancels = 0;
  StreamController<double>? _levels;
  final _halts = StreamController<void>.broadcast();

  @override
  Duration elapsed = Duration.zero;

  @override
  Stream<void> get halted => _halts.stream;

  /// The system halts the recording under the app.
  void halt() => _halts.add(null);

  @override
  bool get isRecording => target != null;

  @override
  Stream<double> get levels => _levels?.stream ?? const Stream.empty();

  /// Holds a start, or a stop, until the test completes it.
  Completer<void>? startGate;
  Completer<void>? stopGate;

  void say(double level) => _levels?.add(level);

  @override
  Future<void> start(File target) async {
    final failure = startFailure;
    if (failure != null) throw failure;
    await startGate?.future;
    this.target = target;
    _levels = StreamController<double>.broadcast();
  }

  @override
  Future<VoiceRecording?> stop() async {
    final target = this.target;
    if (target == null) return null;
    stops++;
    this.target = null;
    await stopGate?.future;
    await _levels?.close();
    return VoiceRecording(
      file: target,
      duration: elapsed,
      waveform: base64Encode(VoiceRecorder.waveformOf(const [0, 1])),
    );
  }

  @override
  Future<void> cancel() async {
    if (target == null) return;
    cancels++;
    target = null;
    await _levels?.close();
  }
}

class _MockCallBloc extends MockBloc<CallEvent, CallState> implements CallBloc {}

class _MockAppPermissions extends Mock implements AppPermissions {}

class _FakeLifecycle implements AppLifecycle {
  @override
  final state = ValueNotifier<AppLifecycleState?>(AppLifecycleState.resumed);

  @override
  final foreground = ValueNotifier<bool>(true);
}

void main() {
  late _FakeRecorder recorder;
  final target = File('/nowhere/voice/source.m4a');

  setUp(() => recorder = _FakeRecorder());

  Widget app(Widget child) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Align(alignment: Alignment.bottomCenter, child: child),
    ),
  );

  group('the microphone button', () {
    testWidgets('is a named button a screen reader can press', (tester) async {
      final handle = tester.ensureSemantics();
      var pressed = 0;

      await tester.pumpWidget(app(VoiceRecordButton(onPressed: () => pressed++)));

      final button = find.bySemanticsIdentifier(messageVoiceRecordId);
      expectTapTargetSemantics(
        tester,
        button,
        label: 'Record a voice message',
        identifier: messageVoiceRecordId,
        isButton: true,
      );
      await tapViaSemantics(tester, button);
      expect(pressed, 1);

      handle.dispose();
    });

    testWidgets('offers nothing while a call has the microphone', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(app(const VoiceRecordButton(onPressed: null)));

      final node = tester.getSemantics(find.bySemanticsIdentifier(messageVoiceRecordId));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

      handle.dispose();
    });
  });

  group('the voice panel', () {
    late List<VoiceRecording> sent;
    late int cancelled;
    late int failed;

    setUp(() {
      sent = [];
      cancelled = 0;
      failed = 0;
    });

    Widget panel({Duration? maxDuration, bool interrupted = false}) => app(
      VoicePanel(
        recorder: recorder,
        target: target,
        maxDuration: maxDuration,
        interrupted: interrupted,
        onSend: sent.add,
        onCancel: () => cancelled++,
        onFailed: () => failed++,
      ),
    );

    testWidgets('starts recording as it opens, and names its time and its two controls', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(panel());
      await tester.pump();

      expect(recorder.target, target);
      expect(find.bySemanticsIdentifier(messageVoicePanelId), findsOneWidget);
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(messageVoiceCancelId),
        label: 'Cancel the recording',
        identifier: messageVoiceCancelId,
        isButton: true,
      );
      expectTapTargetSemantics(
        tester,
        find.bySemanticsIdentifier(messageVoiceSendId),
        label: 'Send the voice message',
        identifier: messageVoiceSendId,
        isButton: true,
      );

      recorder.elapsed = const Duration(seconds: 12);
      recorder.say(0.7);
      await tester.pump(const Duration(milliseconds: 250));

      // Drawn as a clock, read as a length.
      expect(find.text('0:12'), findsOneWidget);
      expect(find.bySemanticsLabel('Recording, 12 seconds'), findsOneWidget);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceCancelId));
      await tester.pump();
      handle.dispose();
    });

    testWidgets('send ends the recording and hands it over', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(panel());
      await tester.pump();
      recorder.elapsed = const Duration(seconds: 5);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceSendId));
      await tester.pump();

      expect(recorder.stops, 1);
      expect(sent.single.duration, const Duration(seconds: 5));
      expect(sent.single.file, target);
      expect(cancelled, 0);

      handle.dispose();
    });

    testWidgets('cancel throws the recording away', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(panel());
      await tester.pump();
      recorder.elapsed = const Duration(seconds: 5);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceCancelId));
      await tester.pump();

      expect(recorder.cancels, 1);
      expect(cancelled, 1);
      expect(sent, isEmpty);

      handle.dispose();
    });

    testWidgets('a recording too short to be a message is thrown away when sent', (tester) async {
      await tester.pumpWidget(panel());
      await tester.pump();
      recorder.elapsed = const Duration(milliseconds: 200);

      await tester.tap(find.bySemanticsIdentifier(messageVoiceSendId));
      await tester.pump();

      expect(sent, isEmpty);
      expect(cancelled, 1);
    });

    testWidgets('stops by itself at the limit, and what is recorded stays ready to send', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(panel(maxDuration: const Duration(minutes: 2)));
      await tester.pump();

      recorder.elapsed = const Duration(minutes: 2);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      expect(recorder.stops, 1);
      expect(sent, isEmpty);
      expect(find.bySemanticsLabel('Recorded, 2 minutes'), findsOneWidget);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceSendId));
      await tester.pump();

      // Not stopped a second time: it is the kept recording that goes.
      expect(recorder.stops, 1);
      expect(sent.single.duration, const Duration(minutes: 2));

      handle.dispose();
    });

    testWidgets('a call, or the app leaving the front, stops it and keeps what is recorded', (tester) async {
      await tester.pumpWidget(panel());
      await tester.pump();
      recorder.elapsed = const Duration(seconds: 8);

      await tester.pumpWidget(panel(interrupted: true));
      await tester.pump();

      expect(recorder.stops, 1);
      expect(recorder.cancels, 0);
      expect(sent, isEmpty);
      expect(find.bySemanticsLabel('Recorded, 8 seconds'), findsOneWidget);

      // Kept in the panel, and thrown away only by the user.
      await tester.tap(find.bySemanticsIdentifier(messageVoiceCancelId));
      await tester.pump();
      expect(cancelled, 1);
    });

    testWidgets('halted by the system, it ends there and keeps what is recorded, with the time it has', (tester) async {
      await tester.pumpWidget(panel());
      await tester.pump();
      // A cellular call rang at the tenth second: the recorder stood still.
      recorder.elapsed = const Duration(seconds: 10);

      recorder.halt();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));

      expect(recorder.stops, 1);
      expect(recorder.cancels, 0);
      expect(sent, isEmpty);
      expect(find.bySemanticsLabel('Recorded, 10 seconds'), findsOneWidget);
    });

    testWidgets('a recording that does not start closes the panel as failed', (tester) async {
      recorder.startFailure = const VoiceRecorderException('no microphone');

      await tester.pumpWidget(panel());
      await tester.pump();

      expect(failed, 1);
      expect(recorder.target, isNull);
    });

    testWidgets('going from under a running recording keeps nothing of it', (tester) async {
      await tester.pumpWidget(panel());
      await tester.pump();

      await tester.pumpWidget(app(const SizedBox()));
      await tester.pump();

      expect(recorder.cancels, 1);
    });

    testWidgets('going while the recording is being started leaves no recording running', (tester) async {
      final gate = recorder.startGate = Completer<void>();
      await tester.pumpWidget(panel());
      await tester.pump();

      await tester.pumpWidget(app(const SizedBox()));
      gate.complete();
      await tester.pump();

      // The recorder outlives the screen: a recording left running would hold
      // the microphone and refuse the next start.
      expect(recorder.isRecording, isFalse);
      expect(recorder.cancels, 1);
    });

    testWidgets('going while send ends the recording hands nothing over', (tester) async {
      await tester.pumpWidget(panel());
      await tester.pump();
      recorder.elapsed = const Duration(seconds: 5);
      final gate = recorder.stopGate = Completer<void>();

      await tester.tap(find.bySemanticsIdentifier(messageVoiceSendId));
      await tester.pump();
      await tester.pumpWidget(app(const SizedBox()));
      gate.complete();
      await tester.pump();

      expect(recorder.stops, 1);
      expect(sent, isEmpty);
    });
  });

  group('the compose bar', () {
    late Directory root;
    late AppDatabase db;
    late AttachmentsRepository cache;
    late AttachmentsOutboxRepository storage;
    late _MockCallBloc callBloc;
    late _MockAppPermissions permissions;
    late List<ComposeAttachment> voices;
    late List<MessagingNotification> notices;

    const limits = AttachmentsInfo(kinds: ['image', 'voice'], maxAudioDurationMs: 60000);

    setUp(() {
      root = Directory.systemTemp.createTempSync('voice_panel_test_');
      db = AppDatabase(NativeDatabase.memory());
      cache = attachmentsRepositoryAt('${root.path}/cache');
      storage = attachmentsOutboxRepositoryAt(db, '${root.path}/outbox', cache);
      callBloc = _MockCallBloc();
      when(() => callBloc.state).thenReturn(const CallState());
      permissions = _MockAppPermissions();
      when(() => permissions.isPermissionGranted(Permission.microphone)).thenAnswer((_) async => true);
      voices = [];
      notices = [];
    });

    tearDown(() async {
      cache.dispose();
      await db.close();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    Widget bar(
      ComposeController compose, {
      AttachmentsInfo? attachments = limits,
      Widget? exchange,
      AttachmentPicker? picker,
    }) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AttachmentsOutboxRepository>.value(value: storage),
        RepositoryProvider<AttachmentsRepository>.value(value: cache),
        RepositoryProvider<AttachmentPicker>.value(value: picker ?? AttachmentPicker()),
        RepositoryProvider<AttachmentPreparer>.value(value: const AttachmentPreparer()),
        RepositoryProvider<VoiceRecorder>.value(value: recorder),
        RepositoryProvider<AppPermissions>.value(value: permissions),
        RepositoryProvider<AppLifecycle>.value(value: _FakeLifecycle()),
      ],
      child: BlocProvider<CallBloc>.value(
        value: callBloc,
        child: app(
          ComposeBar(
            compose: compose,
            onSend: () {},
            attachments: attachments,
            exchange: exchange,
            onSendVoice: voices.add,
            onNotify: notices.add,
          ),
        ),
      ),
    );

    testWidgets('shows the microphone only while there is nothing to send', (tester) async {
      final compose = ComposeController();
      addTearDown(compose.dispose);

      await tester.pumpWidget(bar(compose));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(messageVoiceRecordId).hitTestable(), findsOneWidget);
      expect(find.byIcon(Icons.send).hitTestable(), findsNothing);

      compose.input.text = 'hello';
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(messageVoiceRecordId).hitTestable(), findsNothing);
      expect(find.byIcon(Icons.send).hitTestable(), findsOneWidget);
    });

    testWidgets('has no microphone where voice messages are not taken, and one that is off while the text answers '
        'a message', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);

      await tester.pumpWidget(bar(compose, attachments: const AttachmentsInfo(kinds: ['image'])));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(messageVoiceRecordId), findsNothing);

      await tester.pumpWidget(bar(compose, attachments: null));
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(messageVoiceRecordId), findsNothing);

      // A voice message goes alone: while a reply is open the microphone
      // keeps its place, so the end of the bar is not an empty slot, and
      // takes no press.
      await tester.pumpWidget(bar(compose, exchange: const Text('answering')));
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.bySemanticsIdentifier(messageVoiceRecordId));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

      handle.dispose();
    });

    testWidgets('the microphone is off during a call', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      when(() => callBloc.state).thenReturn(
        CallState(
          activeCalls: [
            ActiveCall(
              direction: CallDirection.outgoing,
              line: 0,
              callId: 'c1',
              handle: const CallkeepHandle.number('1123'),
              createdTime: DateTime(2026, 12, 17),
              video: false,
              processingStatus: CallProcessingStatus.connected,
            ),
          ],
        ),
      );

      await tester.pumpWidget(bar(compose));
      await tester.pumpAndSettle();

      final node = tester.getSemantics(find.bySemanticsIdentifier(messageVoiceRecordId));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

      handle.dispose();
    });

    testWidgets('a press opens the panel in place of the field, and send gives a voice message of its own', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);

      await tester.pumpWidget(bar(compose));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceRecordId));
      await tester.pump();
      await tester.pump();

      expect(find.bySemanticsIdentifier(messageVoicePanelId), findsOneWidget);
      expect(find.bySemanticsIdentifier(messageInputId), findsNothing);
      // Recorded straight into the folder of the file it becomes.
      expect(recorder.target!.path, startsWith('${root.path}/outbox/'));
      expect(recorder.target!.path, endsWith('/source.m4a'));

      recorder.elapsed = const Duration(seconds: 3);
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceSendId));
      // The size of the recording is read from its file before it goes: real work.
      for (var i = 0; i < 20 && voices.isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      final voice = voices.single;
      expect(voice.kind, AttachmentKind.voice);
      expect(voice.contentType, 'audio/mp4');
      expect(voice.durationMs, 3000);
      expect(base64Decode(voice.waveform!), hasLength(VoiceRecorder.waveformSize));
      expect(voice.sourcePath, '${voice.id}/source.m4a');
      expect(find.bySemanticsIdentifier(messageVoicePanelId), findsNothing);
      expect(find.bySemanticsIdentifier(messageInputId), findsOneWidget);
      // The text being written is not part of it.
      expect(compose.attachments, isEmpty);

      handle.dispose();
    });

    /// Opens the voice panel through the microphone of [compose]'s bar, as
    /// [attachments] allows, and answers the longest it records.
    Future<Duration?> longestRecorded(WidgetTester tester, AttachmentsInfo attachments) async {
      final compose = ComposeController();
      addTearDown(compose.dispose);
      // A bar of its own each time, with no panel left open by the one before.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(bar(compose, attachments: attachments));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceRecordId));
      await tester.pump();
      await tester.pump();
      return tester.widget<VoicePanel>(find.byType(VoicePanel)).maxDuration;
    }

    testWidgets('the recording is cut at the shorter of the core\'s cap and what fits the message', (tester) async {
      final handle = tester.ensureSemantics();
      const fiveMinutes = 300000;
      final fitsHalfAMegabyte = VoiceRecorder.longestWithin(500000);
      // The numbers the test stands on: the size ends first here.
      expect(fitsHalfAMegabyte, lessThan(const Duration(milliseconds: fiveMinutes)));
      expect(fitsHalfAMegabyte, greaterThan(const Duration(minutes: 1)));

      expect(
        await longestRecorded(
          tester,
          const AttachmentsInfo(kinds: ['voice'], maxAudioDurationMs: fiveMinutes, maxMessageSize: 500000),
        ),
        fitsHalfAMegabyte,
      );
      expect(
        await longestRecorded(
          tester,
          const AttachmentsInfo(kinds: ['voice'], maxAudioDurationMs: 60000, maxMessageSize: 500000),
        ),
        const Duration(minutes: 1),
      );
      // A chat: no size of a message, the core's cap alone.
      expect(
        await longestRecorded(tester, const AttachmentsInfo(kinds: ['voice'], maxAudioDurationMs: fiveMinutes)),
        const Duration(milliseconds: fiveMinutes),
      );

      handle.dispose();
    });

    testWidgets('a recording that came out over the size of the message is refused as recorded, and not kept', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);

      await tester.pumpWidget(
        bar(
          compose,
          attachments: const AttachmentsInfo(kinds: ['voice'], maxAudioDurationMs: 300000, maxMessageSize: 1000),
        ),
      );
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceRecordId));
      await tester.pump();
      await tester.pump();
      // The stop is counted, the file is measured: here it came out larger.
      final recorded = recorder.target!
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(2000, 1));
      recorder.elapsed = const Duration(seconds: 3);

      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceSendId));
      // The size is read from the file and the folder removed: real work.
      for (var i = 0; i < 50 && (notices.isEmpty || recorded.parent.existsSync()); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      final notice = notices.single as AttachmentRefusedNotification;
      expect((notice.refusal, notice.recorded), (AttachmentRefusal.tooLarge, true));
      expect(voices, isEmpty);
      expect(recorded.parent.existsSync(), isFalse);
      expect(find.bySemanticsIdentifier(messageVoicePanelId), findsNothing);

      handle.dispose();
    });

    testWidgets('without the microphone permission nothing is recorded, and the user is told', (tester) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      when(() => permissions.isPermissionGranted(Permission.microphone)).thenAnswer((_) async => false);
      when(() => permissions.requestMicrophonePermission()).thenAnswer((_) async => PermissionStatus.denied);

      await tester.pumpWidget(bar(compose));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageVoiceRecordId));
      await tester.pump();
      await tester.pump();

      // The microphone alone is asked for, not every permission of the app.
      verify(() => permissions.requestMicrophonePermission()).called(1);
      verifyNever(() => permissions.request());
      expect(notices.single, isA<MicrophoneDeniedNotification>());
      expect(find.bySemanticsIdentifier(messageVoicePanelId), findsNothing);
      expect(recorder.target, isNull);

      handle.dispose();
    });

    testWidgets('a bar gone while a picked file is being copied ends without an error and keeps no copy', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final compose = ComposeController();
      addTearDown(compose.dispose);
      final content = StreamController<List<int>>();
      final picker = _FakePicker([
        PickedFile(name: 'notes.bin', read: () => content.stream, kind: AttachmentKind.file),
      ]);

      await tester.pumpWidget(
        bar(
          compose,
          attachments: const AttachmentsInfo(kinds: ['file']),
          picker: picker,
        ),
      );
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachId));
      await tester.pumpAndSettle();
      await tapViaSemantics(tester, find.bySemanticsIdentifier(messageAttachFileId));
      // The sheet closes and the copy starts; its progress runs without an end.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.pumpWidget(const SizedBox());
      content.add(const [1, 2, 3]);
      // Not awaited: the copy may not be listening yet.
      unawaited(content.close());
      // The copy is real file work.
      for (var i = 0; i < 20 && picker.forgets == 0; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      expect(picker.forgets, 1);
      expect(compose.attachments, isEmpty);
      final outbox = Directory('${root.path}/outbox');
      final left = outbox.existsSync() ? outbox.listSync(recursive: true).whereType<File>().toList() : const <File>[];
      expect(left, isEmpty);

      handle.dispose();
    });
  });
}

/// Hands over the files the test gives, as the system file picker would.
class _FakePicker extends AttachmentPicker {
  _FakePicker(this.files);

  final List<PickedFile> files;
  int forgets = 0;

  @override
  Future<List<PickedFile>> pickFiles() async => files;

  @override
  Future<void> forget() async => forgets++;
}
