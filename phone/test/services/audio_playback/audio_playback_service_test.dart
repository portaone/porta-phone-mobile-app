import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/services/audio_playback/audio_playback.dart';

import '../../mocks/fake_app_lifecycle.dart';

class _MockAudioPlayer extends Mock implements AudioPlayer {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(AudioSource.uri(Uri.parse('file:///fallback')));
    registerFallbackValue(Duration.zero);
  });

  late _MockAudioPlayer player;
  late StreamController<PlayerState> playerStateController;
  late AudioPlaybackService controller;
  late FakeAppLifecycle lifecycle;

  setUp(() {
    lifecycle = FakeAppLifecycle();
    player = _MockAudioPlayer();
    playerStateController = StreamController<PlayerState>.broadcast(sync: true);

    when(() => player.playerStateStream).thenAnswer((_) => playerStateController.stream);
    when(() => player.playing).thenReturn(false);
    when(() => player.stop()).thenAnswer((_) async {});
    when(() => player.dispose()).thenAnswer((_) async {});
    when(() => player.seek(any())).thenAnswer((_) async {});

    controller = AudioPlaybackService(appLifecycle: lifecycle, player: player, setupAudioSession: (_) async {});
  });

  tearDown(() async {
    controller.dispose();
    await playerStateController.close();
  });

  final uri = Uri.parse('file:///test/audio.mp3');

  AudioPlaybackService build() =>
      AudioPlaybackService(appLifecycle: lifecycle, player: player, setupAudioSession: (_) async {});

  group('AudioPlaybackService', () {
    group('a call or another app taking the sound', () {
      test('a chime that only asks to duck plays over the clip; a call or another player stops it', () {
        expect(AudioPlaybackService.stopsClip(AudioInterruptionEvent(true, AudioInterruptionType.duck)), isFalse);
        expect(AudioPlaybackService.stopsClip(AudioInterruptionEvent(true, AudioInterruptionType.pause)), isTrue);
        expect(AudioPlaybackService.stopsClip(AudioInterruptionEvent(true, AudioInterruptionType.unknown)), isTrue);
        expect(AudioPlaybackService.stopsClip(AudioInterruptionEvent(false, AudioInterruptionType.pause)), isFalse);
      });

      late StreamController<void> interruptions;
      late AudioPlaybackService interrupted;

      setUp(() {
        interruptions = StreamController<void>(sync: true);
        when(() => player.pause()).thenAnswer((_) async {});
        when(() => player.play()).thenAnswer((_) async {});
        interrupted = AudioPlaybackService(
          appLifecycle: lifecycle,
          player: player,
          setupAudioSession: (_) async {},
          interruptions: interruptions.stream,
        );
      });

      tearDown(() async {
        interrupted.dispose();
        await interruptions.close();
      });

      test('pauses the playing clip and does not play it again by itself', () async {
        when(() => player.playing).thenReturn(true);
        interruptions.add(null);
        await pumpEventQueue();
        verify(() => player.pause()).called(1);
        verifyNever(() => player.play());
      });
    });

    group('isMidMessage', () {
      setUp(() {
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});
        when(() => player.pause()).thenAnswer((_) async {});
      });

      test('true from the press, before anything has loaded or played', () {
        unawaited(controller.play(id: 'track1', uri: uri, isLocal: true));

        // Set before any await. Neither loading nor playing yet: the one
        // moment that would otherwise read as "nothing going on".
        expect(controller.activeId, 'track1');
        expect(controller.isLoading, isFalse);
        expect(controller.isPlaying, isFalse);
        expect(controller.isMidMessage, isTrue);
      });

      test('false once the message has played out, though it is still held', () async {
        await controller.play(id: 'track1', uri: uri, isLocal: true);

        playerStateController.add(PlayerState(false, ProcessingState.completed));

        expect(controller.activeId, 'track1');
        expect(controller.isMidMessage, isFalse);
      });

      test('true again when a played-out message is started again', () async {
        await controller.play(id: 'track1', uri: uri, isLocal: true);
        playerStateController.add(PlayerState(false, ProcessingState.completed));

        await controller.play(id: 'track1', uri: uri, isLocal: true);

        expect(controller.isMidMessage, isTrue);
      });
    });

    group('play() -- new track', () {
      test('sets isLoading after debounce threshold when source is slow', () {
        fakeAsync((async) {
          final completer = Completer<Duration?>();
          when(() => player.setAudioSource(any())).thenAnswer((_) => completer.future);
          when(() => player.play()).thenAnswer((_) async {});

          unawaited(controller.play(id: 'track1', uri: uri, isLocal: true));
          async.flushMicrotasks();

          expect(controller.isLoading, isFalse);
          async.elapse(const Duration(milliseconds: 200));
          expect(controller.isLoading, isTrue);

          completer.complete(null);
        });
      });

      test('never sets isLoading when source resolves before debounce threshold', () {
        fakeAsync((async) {
          when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
          when(() => player.play()).thenAnswer((_) async {});

          unawaited(controller.play(id: 'track1', uri: uri, isLocal: true));
          async.flushMicrotasks();

          async.elapse(const Duration(milliseconds: 300));

          expect(controller.isLoading, isFalse);
        });
      });

      test('notifies listeners when activeId changes', () {
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});

        var notified = false;
        controller.addListener(() => notified = true);
        unawaited(controller.play(id: 'track1', uri: uri, isLocal: true));

        expect(notified, isTrue);
      });
    });

    group('play() -- another clip while one is held', () {
      test('the clip playing before goes silent while the new one loads', () async {
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});
        await controller.play(id: 'track1', uri: uri, isLocal: true);
        clearInteractions(player);

        final loaded = Completer<Duration?>();
        when(() => player.setAudioSource(any())).thenAnswer((_) => loaded.future);
        unawaited(controller.play(id: 'track2', uri: uri, isLocal: true));
        await Future<void>.delayed(Duration.zero);

        verify(() => player.stop()).called(1);
        verifyNever(() => player.play());
        loaded.complete(null);
      });

      test('a second press on the clip still loading does not resume the one before', () async {
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});
        await controller.play(id: 'track1', uri: uri, isLocal: true);
        clearInteractions(player);

        final loaded = Completer<Duration?>();
        when(() => player.setAudioSource(any())).thenAnswer((_) => loaded.future);
        unawaited(controller.play(id: 'track2', uri: uri, isLocal: true));
        await Future<void>.delayed(Duration.zero);
        await controller.play(id: 'track2', uri: uri, isLocal: true);

        verifyNever(() => player.play());
        loaded.complete(null);
      });
    });

    group('play() -- same id', () {
      test('resumes player when same id is tapped while player is stopped', () async {
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});

        await controller.play(id: 'track1', uri: uri, isLocal: true);
        verify(() => player.play()).called(1);

        when(() => player.playing).thenReturn(false);
        await controller.play(id: 'track1', uri: uri, isLocal: true);

        verify(() => player.play()).called(1); // one more resume call
        verify(() => player.setAudioSource(any())).called(1); // loaded only once
      });

      test('does nothing when same id is tapped while already playing', () async {
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});

        await controller.play(id: 'track1', uri: uri, isLocal: true);
        clearInteractions(player);

        when(() => player.playing).thenReturn(true);
        await controller.play(id: 'track1', uri: uri, isLocal: true);

        verifyNever(() => player.setAudioSource(any()));
        verifyNever(() => player.play());
      });

      test('retries setAudioSource when same id is tapped after an error', () async {
        when(() => player.setAudioSource(any())).thenThrow(Exception('load error'));
        await controller.play(id: 'track1', uri: uri, isLocal: true);
        expect(controller.error, isNotNull);

        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});

        await controller.play(id: 'track1', uri: uri, isLocal: true);

        expect(controller.error, isNull);
        verify(() => player.setAudioSource(any())).called(2);
      });
    });

    group('race condition guard', () {
      test('stale async chain does not update state after a newer play() starts', () {
        fakeAsync((async) {
          final completerA = Completer<Duration?>();
          var callCount = 0;
          when(() => player.setAudioSource(any())).thenAnswer((_) {
            callCount++;
            return callCount == 1 ? completerA.future : Future.value(null);
          });
          when(() => player.play()).thenAnswer((_) async {});

          // Start track A -- its setAudioSource hangs
          unawaited(controller.play(id: 'trackA', uri: uri, isLocal: true));
          async.flushMicrotasks();

          // Start track B before A completes
          unawaited(controller.play(id: 'trackB', uri: uri, isLocal: true));
          async.flushMicrotasks();

          expect(controller.activeId, 'trackB');

          // Now A's setAudioSource completes -- state must remain on B
          completerA.complete(null);
          async.flushMicrotasks();

          expect(controller.activeId, 'trackB');
          expect(controller.error, isNull);
        });
      });

      test('debounce loading timer does not fire for stale generation', () {
        fakeAsync((async) {
          final completerA = Completer<Duration?>();
          var callCount = 0;
          when(() => player.setAudioSource(any())).thenAnswer((_) {
            callCount++;
            return callCount == 1 ? completerA.future : Future.value(null);
          });
          when(() => player.play()).thenAnswer((_) async {});

          unawaited(controller.play(id: 'trackA', uri: uri, isLocal: true));
          async.flushMicrotasks();

          // Switch to B before the 200ms debounce fires
          unawaited(controller.play(id: 'trackB', uri: uri, isLocal: true));
          async.flushMicrotasks();

          // Advance past debounce -- A's timer was cancelled, B's fires but
          // B's source already resolved (callCount==2 returns immediately)
          async.elapse(const Duration(milliseconds: 300));

          expect(controller.isLoading, isFalse);

          completerA.complete(null);
        });
      });
    });

    group('error handling', () {
      test('sets error, clears isLoading and stops the player when setAudioSource throws', () async {
        final exception = Exception('load error');
        when(() => player.setAudioSource(any())).thenThrow(exception);

        await controller.play(id: 'track1', uri: uri, isLocal: true);

        expect(controller.error, exception);
        expect(controller.isLoading, isFalse);
        expect(controller.activeId, 'track1');
        verify(() => player.stop()).called(1);
      });
    });

    group('the route a clip is heard on', () {
      late List<Object> calls;
      late AudioPlaybackService routed;

      setUp(() {
        calls = [];
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});
        routed = AudioPlaybackService(
          appLifecycle: lifecycle,
          player: player,
          setupAudioSession: (route) async => calls.add(route),
          releaseAudioRoute: () async => calls.add('release'),
        );
      });

      tearDown(() => routed.dispose());

      test('a clip starts on the loudspeaker; the earpiece moves it and holds for the next one', () async {
        await routed.play(id: 'track1', uri: uri, isLocal: true);
        expect(routed.route, AudioPlaybackRoute.loudspeaker);
        await routed.setRoute(AudioPlaybackRoute.earpiece);
        await routed.play(id: 'track2', uri: uri, isLocal: true);

        expect(calls, [AudioPlaybackRoute.loudspeaker, AudioPlaybackRoute.earpiece, AudioPlaybackRoute.earpiece]);
      });

      test('the route is given back once the clip stops or plays out', () async {
        await routed.setRoute(AudioPlaybackRoute.earpiece);
        await routed.play(id: 'track1', uri: uri, isLocal: true);
        await routed.stop();
        expect(calls.last, 'release');

        await routed.play(id: 'track2', uri: uri, isLocal: true);
        playerStateController.add(PlayerState(false, ProcessingState.completed));
        await Future<void>.delayed(Duration.zero);
        expect(calls.last, 'release');
      });

      test('the route is given back when the app goes to the background', () async {
        await routed.setRoute(AudioPlaybackRoute.earpiece);
        await routed.play(id: 'track1', uri: uri, isLocal: true);

        lifecycle.current = AppLifecycleState.paused;
        await Future<void>.delayed(Duration.zero);

        expect(calls.last, 'release');
      });

      test('a close right behind the earpiece switch gives the route back after the switch took it', () async {
        final switching = Completer<void>();
        final ordered = AudioPlaybackService(
          appLifecycle: lifecycle,
          player: player,
          setupAudioSession: (route) async {
            if (route == AudioPlaybackRoute.earpiece) await switching.future;
            calls.add(route);
          },
          releaseAudioRoute: () async => calls.add('release'),
        );
        addTearDown(ordered.dispose);
        await ordered.play(id: 'track1', uri: uri, isLocal: true);

        final switched = ordered.setRoute(AudioPlaybackRoute.earpiece);
        final closed = ordered.stop();
        switching.complete();
        await Future.wait([switched, closed]);

        expect(calls, [AudioPlaybackRoute.loudspeaker, AudioPlaybackRoute.earpiece, 'release']);
      });

      test('changing the route with nothing heard touches no session', () async {
        await routed.setRoute(AudioPlaybackRoute.earpiece);

        expect(calls, ['release']);
      });
    });

    group('the waveform of a clip', () {
      late List<String> extracted;
      // The kept peaks by the path of their file.
      late Map<String, List<double>> kept;
      late AudioPlaybackService service;
      // How much of the recording the decoder got through.
      late Duration readLength;
      const dir = '/clips';

      setUp(() {
        readLength = const Duration(seconds: 30);
        extracted = [];
        kept = {};
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});
        when(() => player.duration).thenReturn(const Duration(seconds: 30));
        service = AudioPlaybackService(
          appLifecycle: lifecycle,
          player: player,
          setupAudioSession: (_) async {},
          store: DeviceAudioClipStore(
            shelves: const {AudioClipShelf.voicemail: dir},
            extractPeaks: (file) async {
              extracted.add(file.path);
              return (peaks: [0.2, 1.0, 0.5], length: readLength);
            },
            readPeaks: (file) async => kept[file.path],
            writePeaks: (file, peaks) async => kept[file.path] = peaks,
          ),
        );
      });

      tearDown(() => service.dispose());

      test('is read from the recording once it plays, and kept in the clip cache', () async {
        var heard = 0;
        service.addListener(() => heard++);
        final local = Uri.file('$dir/vm_1.mp3');
        expect(service.peaksOf('track1'), isNull);

        await service.play(id: 'track1', uri: local, isLocal: true, shelf: AudioClipShelf.voicemail, cacheKey: 'vm_1');
        await pumpEventQueue();

        expect(extracted, [local.toFilePath()]);
        expect(service.peaksOf('track1'), [0.2, 1, 0.5]);
        expect(heard, greaterThan(0));
        expect(kept['$dir/vm_1.peaks'], [0.2, 1, 0.5]);
      });

      test('is read once per clip', () async {
        final local = Uri.file('$dir/vm_1.mp3');
        await service.play(id: 'track1', uri: local, isLocal: true);
        await pumpEventQueue();
        await service.stop();
        await service.play(id: 'track1', uri: local, isLocal: true);
        await pumpEventQueue();

        expect(extracted, hasLength(1));
      });

      test('a read cut short of the clip is not kept, and the next play reads it again', () async {
        final local = Uri.file('$dir/vm_1.mp3');
        readLength = const Duration(seconds: 12);
        await service.play(id: 'track1', uri: local, isLocal: true, shelf: AudioClipShelf.voicemail, cacheKey: 'vm_1');
        await pumpEventQueue();

        expect(extracted, hasLength(1));
        expect(service.peaksOf('track1'), isNull);
        expect(kept, isEmpty);

        readLength = const Duration(seconds: 30);
        await service.stop();
        await service.play(id: 'track1', uri: local, isLocal: true, shelf: AudioClipShelf.voicemail, cacheKey: 'vm_1');
        await pumpEventQueue();

        expect(extracted, hasLength(2));
        expect(service.peaksOf('track1'), [0.2, 1, 0.5]);
        expect(kept['$dir/vm_1.peaks'], [0.2, 1, 0.5]);
      });

      test('a row that is not playing gets the peaks an earlier play kept', () async {
        kept['$dir/vm_2.peaks'] = [0.1, 0.9];
        var heard = 0;
        service.addListener(() => heard++);

        service.loadPeaks(id: 'track2', uri: uri, shelf: AudioClipShelf.voicemail, cacheKey: 'vm_2');
        await pumpEventQueue();

        expect(service.peaksOf('track2'), [0.1, 0.9]);
        expect(heard, 1);
        expect(extracted, isEmpty);
      });

      test('a fetched clip plays from its file and keeps its peaks beside it', () async {
        final shelf = Directory.systemTemp.createTempSync('recordings');
        addTearDown(() => shelf.deleteSync(recursive: true));
        final recordings = AudioPlaybackService(
          appLifecycle: lifecycle,
          player: player,
          setupAudioSession: (_) async {},
          store: DeviceAudioClipStore(
            shelves: {AudioClipShelf.callRecordings: shelf.path},
            extractPeaks: (file) async {
              extracted.add(file.path);
              return (peaks: [0.2, 1.0, 0.5], length: readLength);
            },
            readPeaks: (file) async => kept[file.path],
            writePeaks: (file, peaks) async => kept[file.path] = peaks,
          ),
        );
        addTearDown(recordings.dispose);
        final recording = File('${shelf.path}/r1.mp3');

        await recordings.playFetched(
          id: 'rec-1',
          fetch: () async => Uint8List.fromList([1, 2, 3]),
          shelf: AudioClipShelf.callRecordings,
          cacheKey: 'r1.mp3',
        );
        await pumpEventQueue();

        final source = verify(() => player.setAudioSource(captureAny())).captured.single as UriAudioSource;
        expect(source.uri, Uri.file(recording.path));
        expect(recording.readAsBytesSync(), [1, 2, 3]);
        expect(extracted, [recording.path]);
        expect(kept['${recording.path}.peaks'], [0.2, 1, 0.5]);

        kept['${shelf.path}/r2.mp3.peaks'] = [0.3];
        recordings.loadPeaks(id: 'rec-2', shelf: AudioClipShelf.callRecordings, cacheKey: 'r2.mp3');
        await pumpEventQueue();
        expect(recordings.peaksOf('rec-2'), [0.3]);
      });

      test('a clip with nothing kept stays without peaks, and is not read again', () async {
        service.loadPeaks(id: 'track3', uri: uri, shelf: AudioClipShelf.voicemail, cacheKey: 'vm_3');
        await pumpEventQueue();
        kept['$dir/vm_3.peaks'] = [0.5];
        service.loadPeaks(id: 'track3', uri: uri, shelf: AudioClipShelf.voicemail, cacheKey: 'vm_3');
        await pumpEventQueue();

        expect(service.peaksOf('track3'), isNull);
      });
    });

    group('a clip fetched before it plays', () {
      setUp(() {
        // Held in memory: what is asked here is the player's, not where the
        // clip is kept.
        controller.dispose();
        controller = AudioPlaybackService(
          appLifecycle: lifecycle,
          player: player,
          setupAudioSession: (_) async {},
          store: WebAudioClipStore(),
        );
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});
      });

      test('is loading while its file comes, then plays', () {
        fakeAsync((async) {
          final bytes = Completer<Uint8List>();
          unawaited(
            controller.playFetched(
              id: 'rec-1',
              fetch: () => bytes.future,
              shelf: AudioClipShelf.callRecordings,
              cacheKey: 'rec-1',
            ),
          );
          async.elapse(const Duration(seconds: 1));

          expect(controller.activeId, 'rec-1');
          expect(controller.isLoading, isTrue);
          verifyNever(() => player.setAudioSource(any()));

          bytes.complete(Uint8List.fromList([1]));
          async.flushMicrotasks();

          expect(controller.isLoading, isFalse);
          verify(() => player.play()).called(1);
        });
      });

      test('a fetch that fails is the clip failing, and the next press fetches again', () async {
        var fetches = 0;
        Future<Uint8List> fetch() async {
          if (fetches++ == 0) throw const SocketException('offline');
          return Uint8List.fromList([1]);
        }

        await controller.playFetched(
          id: 'rec-1',
          fetch: fetch,
          shelf: AudioClipShelf.callRecordings,
          cacheKey: 'rec-1',
        );
        expect(controller.error, isA<SocketException>());

        await controller.playFetched(
          id: 'rec-1',
          fetch: fetch,
          shelf: AudioClipShelf.callRecordings,
          cacheKey: 'rec-1',
        );
        expect(controller.error, isNull);
        expect(fetches, 2);
        verify(() => player.play()).called(1);
      });
    });

    group('stop()', () {
      test('clears activeId, error and isLoading, stops the player and notifies', () async {
        when(() => player.setAudioSource(any())).thenAnswer((_) async => null);
        when(() => player.play()).thenAnswer((_) async {});
        await controller.play(id: 'track1', uri: uri, isLocal: true);
        expect(controller.activeId, 'track1');

        var notified = false;
        controller.addListener(() => notified = true);
        await controller.stop();

        expect(controller.activeId, isNull);
        expect(controller.error, isNull);
        expect(controller.isLoading, isFalse);
        expect(notified, isTrue);
        verify(() => player.stop()).called(1);
      });

      test('invalidates an in-flight play() chain', () {
        fakeAsync((async) {
          final completer = Completer<Duration?>();
          when(() => player.setAudioSource(any())).thenAnswer((_) => completer.future);
          when(() => player.play()).thenAnswer((_) async {});

          unawaited(controller.play(id: 'track1', uri: uri, isLocal: true));
          async.flushMicrotasks();

          unawaited(controller.stop());
          async.flushMicrotasks();
          expect(controller.activeId, isNull);

          // Nor does the pending loading debounce fire.
          async.elapse(const Duration(milliseconds: 300));
          expect(controller.isLoading, isFalse);

          // The stale chain resolves -- it must not resurrect the track or start playback.
          completer.complete(null);
          async.flushMicrotasks();

          expect(controller.activeId, isNull);
          verifyNever(() => player.play());
        });
      });
    });

    group('app lifecycle', () {
      test('a clip still on its way is dropped, not played in the background', () async {
        final bytes = Completer<Uint8List>();
        unawaited(
          controller.playFetched(
            id: 'rec-1',
            fetch: () => bytes.future,
            shelf: AudioClipShelf.callRecordings,
            cacheKey: 'rec-1',
          ),
        );
        await Future<void>.delayed(Duration.zero);

        lifecycle.current = AppLifecycleState.inactive;
        lifecycle.current = AppLifecycleState.hidden;
        lifecycle.current = AppLifecycleState.paused;
        bytes.complete(Uint8List.fromList([1]));
        await Future<void>.delayed(Duration.zero);

        expect(controller.activeId, isNull);
        verifyNever(() => player.setAudioSource(any()));
        verifyNever(() => player.play());
      });

      test('stops player when app is paused, and on no other state', () {
        lifecycle.current = AppLifecycleState.inactive;
        lifecycle.current = AppLifecycleState.hidden;
        lifecycle.current = AppLifecycleState.inactive;
        lifecycle.current = AppLifecycleState.resumed;
        verifyNever(() => player.stop());

        lifecycle.current = AppLifecycleState.inactive;
        lifecycle.current = AppLifecycleState.hidden;
        lifecycle.current = AppLifecycleState.paused;
        verify(() => player.stop()).called(1);
      });
    });

    group('playback completion', () {
      test('resets player to start when track finishes', () async {
        playerStateController.add(PlayerState(false, ProcessingState.completed));
        await Future<void>.delayed(Duration.zero);

        verify(() => player.stop()).called(1);
        verify(() => player.seek(Duration.zero)).called(1);
      });
    });

    group('dispose', () {
      test('pending loading debounce does not fire after dispose', () {
        fakeAsync((async) {
          final c = build();
          final completer = Completer<Duration?>();
          when(() => player.setAudioSource(any())).thenAnswer((_) => completer.future);

          unawaited(c.play(id: 'track1', uri: uri, isLocal: true));
          async.flushMicrotasks();

          c.dispose();

          async.elapse(const Duration(milliseconds: 300));
          expect(c.isLoading, isFalse);

          completer.complete(null);
        });
      });
    });
  });
}
