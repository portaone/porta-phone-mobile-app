import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:audio_session/audio_session.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

import 'attachment_media_player.dart';

final _logger = Logger('AttachmentPlaybackController');

/// The one player of the sounds of a conversation screen: which sound is
/// active, whether it loads, plays or failed, and the stop when the app leaves
/// the front. A screen that shows voice messages or audio files provides one
/// and plays through it, so two sounds never play at once.
///
/// A sound is played as the video of a message is, by the player of one
/// attachment ([AttachmentMediaPlayer]): from its file when the device has
/// it, else from its link through the player's own cache, so that one
/// download both plays the sound and keeps it. One such player is held at a
/// time, that of the active sound.
class AttachmentPlaybackController extends ChangeNotifier {
  AttachmentPlaybackController({
    required AppLifecycle appLifecycle,
    required AttachmentsRepository attachmentsRepository,
    AttachmentMediaPlayerFactory playerOf = AttachmentMediaPlayer.of,
    Future<void> Function()? setupAudioSession,
  }) : _appLifecycleState = appLifecycle.state,
       _attachmentsRepository = attachmentsRepository,
       _playerOf = playerOf,
       _setupAudioSession = setupAudioSession ?? _defaultSetupAudioSession {
    _appLifecycleState.addListener(_onAppLifecycleStateChanged);
  }

  static Future<void> _defaultSetupAudioSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());
  }

  final ValueListenable<AppLifecycleState?> _appLifecycleState;
  final AttachmentsRepository _attachmentsRepository;
  final AttachmentMediaPlayerFactory _playerOf;
  final Future<void> Function() _setupAudioSession;

  /// The player of the active sound; none while the sound is on its way to
  /// one, after a failure and while nothing is active.
  AttachmentMediaPlayer? _player;
  String? _activeId;
  bool _lastPlaying = false;

  /// The sound was asked to play and not to pause since.
  bool _wanted = false;
  bool _lastReady = false;
  bool _isLoading = false;
  bool _playedOut = false;
  Object? _error;
  final _position = ValueNotifier<Duration>(Duration.zero);
  final _loadingDebounce = Debounce(const Duration(milliseconds: 200));
  int _generation = 0;
  bool _soundTaken = false;
  double _speed = speeds.first;

  /// The speeds a sound can be heard at, in the order [cycleSpeed] steps
  /// through; the first is the one it was recorded at.
  static const speeds = [1.0, 1.5, 2.0];

  /// The speed sounds are heard at. It is the screen's: a choice made for one
  /// sound holds for the next.
  double get speed => _speed;

  /// Moves to the next of [speeds], from the last one back to the first.
  Future<void> cycleSpeed() async {
    _speed = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    notifyListeners();
    await _player?.setSpeed(_speed);
  }

  /// Whether something else has the device's sound now - a call - so that
  /// nothing is started here. Starting a sound would play it over the call,
  /// and on iOS it sets the shared audio session up for playback alone, from
  /// under the call, so the far end may stop hearing the user.
  bool get soundTaken => _soundTaken;

  /// Says whether the sound is taken. Once it is, what plays is stopped; a
  /// sound on its way into the player is given up by the same stop.
  set soundTaken(bool taken) {
    if (_soundTaken == taken) return;
    _soundTaken = taken;
    if (taken) {
      unawaited(stop());
    } else {
      notifyListeners();
    }
  }

  String? get activeId => _activeId;
  bool get isLoading => _isLoading;
  Object? get error => _error;

  /// Whether the active sound plays. A sound that waits for data in the middle
  /// - after a move along it, on a slow network - still counts as playing: its
  /// player says it does not for that moment, and the control would flick to
  /// "play" and back.
  bool get isPlaying {
    final player = _player;
    if (player == null) return false;
    return player.isPlaying || (_wanted && player.isReady && player.isBuffering);
  }

  /// Where the active sound is. Told apart from the other changes, which
  /// rebuild every sound of the screen: this one moves ten times a second.
  ValueListenable<Duration> get position => _position;

  /// How long the active sound lasts; null until its player has read it.
  Duration? get duration => _player?.duration;

  /// Whether the player holds a message that was started and has not played
  /// to the end: playing, loading, paused, or cut short by the app going to
  /// the background. A message that played out is still held - it can be
  /// played again - but nobody is in the middle of it.
  bool get isMidMessage => _activeId != null && _error == null && !_playedOut;

  void _onAppLifecycleStateChanged() {
    if (_appLifecycleState.value == AppLifecycleState.paused) unawaited(pause());
  }

  Future<void> play(MessageAttachment attachment) async {
    // Asked here too, not only by who calls: a call may have begun while the
    // caller was getting the sound.
    if (_soundTaken) return;

    // Resume same track -- but fall through if previous attempt left an error.
    if (_activeId == attachment.id && _error == null) {
      _playedOut = false;
      _wanted = true;
      if (!isPlaying && !_isLoading) await _player?.play();
      return;
    }

    final generation = ++_generation;

    _drop();
    _activeId = attachment.id;
    _wanted = true;
    _playedOut = false;
    _error = null;
    _position.value = Duration.zero;
    // Show the player UI immediately (optimistic); only show loading spinner
    // if the sound takes longer than the debounce threshold to open (e.g. slow network).
    // This prevents a blink on a sound the device has, where opening is near-instant.
    _loadingDebounce.schedule(() {
      if (_generation == generation) {
        _isLoading = true;
        notifyListeners();
      }
    });
    notifyListeners();

    try {
      await _setupAudioSession();
      if (_generation != generation) return;

      final player = _playerOf(attachment, _attachmentsRepository)..addListener(_onPlayerChanged);
      _player = player;
      await player.setSpeed(_speed);
      if (_generation != generation) return;
      await player.open();
      if (_generation != generation) return;

      // The player keeps the failure of an open to itself.
      if (player.error case final failure?) throw failure;
      _settled();
      notifyListeners();
    } catch (e, s) {
      if (_generation != generation) return;
      _logger.warning('Playback error for an attachment: ${e.runtimeType}', e, s);
      _fail(e);
    }
  }

  /// Stops playback and clears the active track. Used when the active
  /// message disappears from the list (deleted locally or remotely) --
  /// the player is screen-scoped, so nothing else would stop it.
  Future<void> stop() async {
    _generation++;
    _loadingDebounce.cancel();
    _drop();
    _activeId = null;
    _error = null;
    _isLoading = false;
    _position.value = Duration.zero;
    notifyListeners();
  }

  Future<void> pause() async {
    _wanted = false;
    await _player?.pause();
  }

  Future<void> resume() async {
    if (_soundTaken) return;
    _playedOut = false;
    _wanted = true;
    await _player?.play();
  }

  void seek(Duration position) {
    _position.value = position;
    unawaited(_player?.seek(position));
  }

  /// The sound is in its player, or will not be: the mark of loading goes.
  void _settled() {
    _loadingDebounce.cancel();
    _isLoading = false;
  }

  void _fail(Object error) {
    _settled();
    _error = error;
    _drop();
    notifyListeners();
  }

  /// Closes the player held, which lets go of what it read through the cache.
  void _drop() {
    final player = _player;
    _player = null;
    _lastPlaying = false;
    _lastReady = false;
    _wanted = false;
    player?.removeListener(_onPlayerChanged);
    player?.dispose();
  }

  void _onPlayerChanged() {
    final player = _player;
    if (player == null) return;

    // A sound that stops being readable in the middle: its link ran out and a
    // new one did not help, or its file went.
    if (player.error case final failure? when player.isReady) {
      _fail(failure);
      return;
    }

    var changed = false;
    if (player.isEnded) {
      // The player rests at the end of what it played; the sound is shown at
      // its start, where the next press plays it from.
      _wanted = false;
      if (!_playedOut) {
        _playedOut = true;
        changed = true;
      }
      _position.value = Duration.zero;
    } else {
      _position.value = player.position;
    }
    if (player.isReady != _lastReady) {
      _lastReady = player.isReady;
      if (_lastReady) _settled();
      changed = true;
    }
    // The play/pause control reads `isPlaying`, and pause() / resume() alone
    // rebuild nothing: without this the button keeps offering the action it
    // has already performed until some other event repaints it.
    if (isPlaying != _lastPlaying) {
      _lastPlaying = isPlaying;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    // A sound still on its way into a player is given up: what is left of its
    // start sees another generation and neither opens a player nor tells anyone.
    _generation++;
    _appLifecycleState.removeListener(_onAppLifecycleStateChanged);
    _loadingDebounce.dispose();
    _drop();
    _position.dispose();
    super.dispose();
  }
}
