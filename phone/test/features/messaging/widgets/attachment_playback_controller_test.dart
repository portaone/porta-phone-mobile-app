import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_media_player.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_playback_controller.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

import '../../../mocks/fake_app_lifecycle.dart';

class _MockAttachmentsRepository extends Mock implements AttachmentsRepository {}

/// The player of one attachment as the controller sees it: it opens when the
/// test lets it, and says what the test makes it say.
class _FakePlayer extends AttachmentMediaPlayer {
  _FakePlayer(this.id, {this.opened, this.openFailure});

  final String id;

  /// When given, [open] waits for it.
  final Completer<void>? opened;

  /// What [open] ends in, in place of a sound ready to play.
  final Object? openFailure;

  int opens = 0;
  int plays = 0;
  int pauses = 0;
  final sought = <Duration>[];
  final speeds = <double>[];
  bool disposed = false;

  @override
  bool isReady = false;

  @override
  bool isPlaying = false;

  @override
  bool isBuffering = false;

  @override
  bool isEnded = false;

  @override
  Duration position = Duration.zero;

  @override
  Duration? duration;

  @override
  double? get aspectRatio => null;

  @override
  bool get hasPicture => false;

  @override
  Object? error;

  void change(void Function() to) {
    to();
    if (!disposed) notifyListeners();
  }

  @override
  Future<void> open({bool autoPlay = true}) async {
    opens++;
    await opened?.future;
    if (disposed) return;
    if (openFailure != null) {
      change(() => error = openFailure);
      return;
    }
    change(() {
      isReady = true;
      isPlaying = autoPlay;
      duration = const Duration(seconds: 60);
    });
  }

  @override
  Future<void> play() async {
    plays++;
    change(() {
      isPlaying = true;
      isEnded = false;
    });
  }

  @override
  Future<void> pause() async {
    pauses++;
    change(() => isPlaying = false);
  }

  @override
  Future<void> seek(Duration position) async {
    sought.add(position);
    change(() => this.position = position);
  }

  @override
  Future<void> setSpeed(double speed) async => speeds.add(speed);

  @override
  Widget buildView(BuildContext context) => const SizedBox.shrink();

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

MessageAttachment _sound(String id) => MessageAttachment(id: id, position: 0, kindName: 'audio', statusName: 'ready');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAppLifecycle lifecycle;
  late AttachmentPlaybackController controller;

  /// Every player the controller made, in the order it made them.
  late List<_FakePlayer> players;

  /// How the next players are made; the plain one opens at once.
  late _FakePlayer Function(String id) make;

  AttachmentPlaybackController build() => AttachmentPlaybackController(
    appLifecycle: lifecycle,
    attachmentsRepository: _MockAttachmentsRepository(),
    playerOf: (attachment, _) {
      final player = make(attachment.id);
      players.add(player);
      return player;
    },
    setupAudioSession: () async {},
  );

  setUp(() {
    lifecycle = FakeAppLifecycle();
    players = [];
    make = _FakePlayer.new;
    controller = build();
  });

  tearDown(() => controller.dispose());

  final track1 = _sound('track1');
  final track2 = _sound('track2');

  group('AttachmentPlaybackController', () {
    test('holds nothing at first', () {
      expect(controller.activeId, isNull);
      expect(controller.isLoading, isFalse);
      expect(controller.isPlaying, isFalse);
      expect(controller.error, isNull);
      expect(controller.duration, isNull);
      expect(controller.position.value, Duration.zero);
    });

    group('isMidMessage', () {
      test('nothing held is nothing in the middle', () {
        expect(controller.isMidMessage, isFalse);
      });

      test('true from the press, before anything has loaded or played', () {
        unawaited(controller.play(track1));

        // Neither loading nor playing yet: the one moment that would otherwise
        // read as "nothing going on".
        expect(controller.isLoading, isFalse);
        expect(controller.isPlaying, isFalse);
        expect(controller.isMidMessage, isTrue);
      });

      test('stays true through a pause', () async {
        await controller.play(track1);
        await controller.pause();

        expect(controller.isMidMessage, isTrue);
      });

      test('false once the message has played out, though it is still held', () async {
        await controller.play(track1);

        players.single.change(() {
          players.single.isPlaying = false;
          players.single.isEnded = true;
        });

        expect(controller.activeId, 'track1');
        expect(controller.isMidMessage, isFalse);
      });

      test('true again when a played-out message is started again', () async {
        await controller.play(track1);
        players.single.change(() {
          players.single.isPlaying = false;
          players.single.isEnded = true;
        });

        await controller.play(track1);

        expect(controller.isMidMessage, isTrue);
        expect(players, hasLength(1));
        expect(players.single.plays, 1);
      });

      test('false after stop()', () async {
        await controller.play(track1);
        await controller.stop();

        expect(controller.isMidMessage, isFalse);
      });
    });

    group('play() -- new track', () {
      test('sets activeId immediately before any await', () {
        unawaited(controller.play(track1));

        expect(controller.activeId, 'track1');
      });

      test('does not set isLoading immediately (optimistic UI)', () {
        unawaited(controller.play(track1));

        expect(controller.isLoading, isFalse);
      });

      test('sets isLoading after debounce threshold when the sound opens slowly, and clears it once it has', () {
        fakeAsync((async) {
          final opened = Completer<void>();
          make = (id) => _FakePlayer(id, opened: opened);

          unawaited(controller.play(track1));
          async.flushMicrotasks();

          expect(controller.isLoading, isFalse);
          async.elapse(const Duration(milliseconds: 200));
          expect(controller.isLoading, isTrue);

          opened.complete();
          async.flushMicrotasks();
          expect(controller.isLoading, isFalse);
          expect(controller.isPlaying, isTrue);
        });
      });

      test('never sets isLoading when the sound opens before debounce threshold', () {
        fakeAsync((async) {
          unawaited(controller.play(track1));
          async.flushMicrotasks();

          async.elapse(const Duration(milliseconds: 300));

          expect(controller.isLoading, isFalse);
        });
      });

      test('opens a player of the attachment, which plays', () async {
        await controller.play(track1);

        expect(players.single.id, 'track1');
        expect(players.single.opens, 1);
        expect(controller.isPlaying, isTrue);
        expect(controller.duration, const Duration(seconds: 60));
      });

      test('notifies listeners when activeId changes', () {
        var notified = false;
        controller.addListener(() => notified = true);
        unawaited(controller.play(track1));

        expect(notified, isTrue);
      });

      test('another sound closes the player of the one before', () async {
        await controller.play(track1);
        await controller.play(track2);

        expect(players, hasLength(2));
        expect(players.first.disposed, isTrue);
        expect(players.last.disposed, isFalse);
        expect(controller.activeId, 'track2');
      });

      test('clears previous error when switching to a new track', () async {
        make = (id) => _FakePlayer(id, openFailure: Exception('load error'));
        await controller.play(track1);
        expect(controller.error, isNotNull);

        make = _FakePlayer.new;
        unawaited(controller.play(track2));

        expect(controller.error, isNull);
      });
    });

    group('while something else has the sound', () {
      test('nothing is started', () async {
        controller.soundTaken = true;

        await controller.play(track1);

        expect(controller.activeId, isNull);
        expect(players, isEmpty);
      });

      test('what plays is stopped, and a paused sound is not taken up again', () async {
        await controller.play(track1);

        controller.soundTaken = true;
        await controller.resume();

        expect(controller.activeId, isNull);
        expect(players.single.disposed, isTrue);
        expect(players.single.plays, 0);
      });

      test('a sound still on its way into the player when the sound is taken is given up', () async {
        final opened = Completer<void>();
        make = (id) => _FakePlayer(id, opened: opened);

        final playing = controller.play(track1);
        await Future<void>.delayed(Duration.zero);
        controller.soundTaken = true;
        opened.complete();
        await playing;

        expect(players.single.disposed, isTrue);
        expect(controller.activeId, isNull);
        expect(controller.isPlaying, isFalse);
      });

      test('once the sound is free again a sound is started as before, and who watches is told', () async {
        controller.soundTaken = true;
        var told = 0;
        controller.addListener(() => told++);

        controller.soundTaken = false;
        expect(told, 1);
        await controller.play(track1);

        expect(controller.isPlaying, isTrue);
      });
    });

    group('play() -- same id', () {
      test('resumes the player when same id is tapped while it is paused', () async {
        await controller.play(track1);
        await controller.pause();

        await controller.play(track1);

        expect(players, hasLength(1));
        expect(players.single.opens, 1);
        expect(players.single.plays, 1);
      });

      test('does nothing when same id is tapped while already playing', () async {
        await controller.play(track1);

        await controller.play(track1);

        expect(players, hasLength(1));
        expect(players.single.opens, 1);
        expect(players.single.plays, 0);
      });

      test('opens anew when same id is tapped after an error', () async {
        make = (id) => _FakePlayer(id, openFailure: Exception('load error'));
        await controller.play(track1);
        expect(controller.error, isNotNull);

        make = _FakePlayer.new;
        await controller.play(track1);

        expect(controller.error, isNull);
        expect(players, hasLength(2));
        expect(controller.isPlaying, isTrue);
      });
    });

    group('race condition guard', () {
      test('stale async chain does not update state after a newer play() starts', () {
        fakeAsync((async) {
          final openedA = Completer<void>();
          make = (id) => id == 'trackA' ? _FakePlayer(id, opened: openedA) : _FakePlayer(id);

          // Start track A -- its open hangs
          unawaited(controller.play(_sound('trackA')));
          async.flushMicrotasks();

          // Start track B before A completes
          unawaited(controller.play(_sound('trackB')));
          async.flushMicrotasks();

          expect(controller.activeId, 'trackB');

          // Now A's open completes -- state must remain on B
          openedA.complete();
          async.flushMicrotasks();

          expect(controller.activeId, 'trackB');
          expect(controller.error, isNull);
          expect(players.first.disposed, isTrue);
          expect(players.first.isPlaying, isFalse);
        });
      });

      test('debounce loading timer does not fire for stale generation', () {
        fakeAsync((async) {
          final openedA = Completer<void>();
          make = (id) => id == 'trackA' ? _FakePlayer(id, opened: openedA) : _FakePlayer(id);

          unawaited(controller.play(_sound('trackA')));
          async.flushMicrotasks();

          // Switch to B before the 200ms debounce fires
          unawaited(controller.play(_sound('trackB')));
          async.flushMicrotasks();

          // Advance past debounce -- A's timer was cancelled, and B opened at once
          async.elapse(const Duration(milliseconds: 300));

          expect(controller.isLoading, isFalse);

          openedA.complete();
        });
      });
    });

    group('error handling', () {
      test('sets error, clears isLoading and closes the player when the sound does not open', () async {
        final exception = Exception('load error');
        make = (id) => _FakePlayer(id, openFailure: exception);

        await controller.play(track1);

        expect(controller.error, exception);
        expect(controller.isLoading, isFalse);
        expect(controller.activeId, 'track1');
        expect(players.single.disposed, isTrue);
      });

      test('a sound that stops being readable in the middle fails the same way', () async {
        await controller.play(track1);
        final failure = StateError('gone');

        players.single.change(() => players.single.error = failure);

        expect(controller.error, failure);
        expect(controller.activeId, 'track1');
        expect(controller.isPlaying, isFalse);
        expect(players.single.disposed, isTrue);
      });
    });

    group('stop()', () {
      test('clears activeId, error and isLoading, closes the player and notifies', () async {
        await controller.play(track1);
        expect(controller.activeId, 'track1');

        var notified = false;
        controller.addListener(() => notified = true);
        await controller.stop();

        expect(controller.activeId, isNull);
        expect(controller.error, isNull);
        expect(controller.isLoading, isFalse);
        expect(notified, isTrue);
        expect(players.single.disposed, isTrue);
      });

      test('invalidates an in-flight play() chain', () {
        fakeAsync((async) {
          final opened = Completer<void>();
          make = (id) => _FakePlayer(id, opened: opened);

          unawaited(controller.play(track1));
          async.flushMicrotasks();

          unawaited(controller.stop());
          async.flushMicrotasks();
          expect(controller.activeId, isNull);

          // The stale chain resolves -- it must not resurrect the track or start playback.
          opened.complete();
          async.flushMicrotasks();

          expect(controller.activeId, isNull);
          expect(controller.isPlaying, isFalse);
        });
      });

      test('cancels a pending loading debounce', () {
        fakeAsync((async) {
          final opened = Completer<void>();
          make = (id) => _FakePlayer(id, opened: opened);

          unawaited(controller.play(track1));
          async.flushMicrotasks();

          unawaited(controller.stop());
          async.elapse(const Duration(milliseconds: 300));

          expect(controller.isLoading, isFalse);

          opened.complete();
        });
      });
    });

    group('pause / resume / seek', () {
      test('pause() pauses the player', () async {
        await controller.play(track1);
        await controller.pause();

        expect(players.single.pauses, 1);
        expect(controller.isPlaying, isFalse);
      });

      test('resume() plays it again', () async {
        await controller.play(track1);
        await controller.pause();
        await controller.resume();

        expect(players.single.plays, 1);
        expect(controller.isPlaying, isTrue);
      });

      test('seek() moves the player, and the position at once', () async {
        await controller.play(track1);

        controller.seek(const Duration(seconds: 10));

        expect(controller.position.value, const Duration(seconds: 10));
        expect(players.single.sought, [const Duration(seconds: 10)]);
      });

      test('with nothing held they do nothing', () async {
        await controller.pause();
        await controller.resume();
        controller.seek(const Duration(seconds: 10));

        expect(players, isEmpty);
      });
    });

    group('speed', () {
      test('a sound is heard as recorded at first', () async {
        expect(controller.speed, 1.0);

        await controller.play(track1);

        expect(players.single.speeds, [1.0]);
      });

      test('a step moves the sound held to the next speed and tells who watches, round to the first', () async {
        await controller.play(track1);
        var told = 0;
        controller.addListener(() => told++);

        await controller.cycleSpeed();
        expect(controller.speed, 1.5);
        await controller.cycleSpeed();
        expect(controller.speed, 2.0);
        await controller.cycleSpeed();
        expect(controller.speed, 1.0);

        expect(players.single.speeds, [1.0, 1.5, 2.0, 1.0]);
        expect(told, 3);
      });

      test('the speed chosen holds for the next sound of the screen', () async {
        await controller.play(track1);
        await controller.cycleSpeed();

        await controller.play(track2);

        expect(players.last.speeds, [1.5]);
      });

      test('with nothing held a step is kept for the sound to come', () async {
        await controller.cycleSpeed();
        await controller.play(track1);

        expect(players.single.speeds, [1.5]);
      });
    });

    group('what the player tells', () {
      test('the position follows the player without a rebuild of the screen', () async {
        await controller.play(track1);
        var told = 0;
        controller.addListener(() => told++);

        players.single.change(() => players.single.position = const Duration(seconds: 7));

        expect(controller.position.value, const Duration(seconds: 7));
        expect(told, 0);
      });

      test('a sound that waits for data in the middle still counts as playing', () async {
        await controller.play(track1);
        var told = 0;
        controller.addListener(() => told++);

        // As a player does after a move along the sound: not playing while it waits.
        players.single.change(() {
          players.single.isPlaying = false;
          players.single.isBuffering = true;
        });

        expect(controller.isPlaying, isTrue);
        expect(told, 0);
      });

      test('a paused sound that waits for data does not', () async {
        await controller.play(track1);
        await controller.pause();

        players.single.change(() => players.single.isBuffering = true);

        expect(controller.isPlaying, isFalse);
      });

      test('a sound the platform paused is told as paused', () async {
        await controller.play(track1);
        var told = 0;
        controller.addListener(() => told++);

        players.single.change(() => players.single.isPlaying = false);

        expect(controller.isPlaying, isFalse);
        expect(told, 1);
      });
    });

    group('app lifecycle', () {
      test('pauses the sound when app is paused', () async {
        await controller.play(track1);

        lifecycle.current = AppLifecycleState.inactive;
        lifecycle.current = AppLifecycleState.hidden;
        lifecycle.current = AppLifecycleState.paused;

        expect(players.single.pauses, 1);
        expect(controller.activeId, 'track1');
      });

      test('does not pause it on other lifecycle states', () async {
        await controller.play(track1);

        lifecycle.current = AppLifecycleState.inactive;
        lifecycle.current = AppLifecycleState.hidden;
        lifecycle.current = AppLifecycleState.inactive;
        lifecycle.current = AppLifecycleState.resumed;

        expect(players.single.pauses, 0);
      });
    });

    group('playback completion', () {
      test('a sound that played out is shown at its start and no longer plays', () async {
        await controller.play(track1);
        var told = 0;
        controller.addListener(() => told++);

        players.single.change(() {
          players.single.position = const Duration(seconds: 60);
          players.single.isPlaying = false;
          players.single.isEnded = true;
        });

        expect(controller.position.value, Duration.zero);
        expect(controller.isPlaying, isFalse);
        expect(controller.activeId, 'track1');
        expect(told, 1);
      });
    });

    group('dispose', () {
      test('pending loading debounce does not fire after dispose', () {
        fakeAsync((async) {
          final c = build();
          final opened = Completer<void>();
          make = (id) => _FakePlayer(id, opened: opened);

          unawaited(c.play(track1));
          async.flushMicrotasks();

          c.dispose();

          async.elapse(const Duration(milliseconds: 300));
          expect(c.isLoading, isFalse);

          opened.complete();
        });
      });

      test('closes the player held', () async {
        final c = build();
        await c.play(track1);

        c.dispose();

        expect(players.single.disposed, isTrue);
      });

      test('a sound still on its way into a player is given up, and nobody is told after', () async {
        final c = build();
        final opened = Completer<void>();
        make = (id) => _FakePlayer(id, opened: opened);
        final playing = c.play(track1);
        await Future<void>.delayed(Duration.zero);

        c.dispose();
        opened.complete();
        await playing;

        expect(players.single.disposed, isTrue);
        expect(players.single.isPlaying, isFalse);
      });

      test('a sound asked for just before is not opened at all', () async {
        final c = build();
        final playing = c.play(track1);

        c.dispose();
        await playing;

        expect(players, isEmpty);
      });
    });
  });
}
