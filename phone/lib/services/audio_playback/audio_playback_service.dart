import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:async/async.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as path;

import 'package:webtrit_phone/data/app_lifecycle.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/utils/utils.dart';

import 'audio_peaks.dart' as audio_peaks;

final _logger = Logger('AudioPlaybackService');

/// Where the active clip is heard.
enum AudioPlaybackRoute {
  /// The loudspeaker, or whatever the system plays media on (a headset, a car).
  loudspeaker,

  /// The earpiece, held to the ear like a call: a message heard in a public
  /// place without everyone around hearing it too.
  earpiece,
}

/// What the mini player says about the active clip.
class AudioClipCaption {
  const AudioClipCaption({required this.title, this.subtitle});

  /// Who or what the clip is: the sender of a message, the other side of a
  /// recorded call.
  final String title;

  /// What kind of clip it is and when, under the title.
  final String? subtitle;
}

/// The one audio player of a signed-in session: voicemail messages today,
/// call recordings and any other clip later.
///
/// One clip is active at a time across the whole app - starting another one
/// stops the first and drops its position - so the player is held by the main
/// shell and every screen that shows a clip only reads this state and asks for
/// play, pause or seek. While a clip is active the mini player under the
/// toolbars shows it on every screen, the one it was started on too.
class AudioPlaybackService extends ChangeNotifier {
  AudioPlaybackService({
    required AppLifecycle appLifecycle,
    AudioPlayer? player,
    Future<void> Function(AudioPlaybackRoute route)? setupAudioSession,
    Future<void> Function()? releaseAudioRoute,
    Future<audio_peaks.ReadPeaks?> Function(File audio)? extractPeaks,
    Future<List<double>?> Function(File file)? readPeaks,
    Future<void> Function(File file, List<double> peaks)? writePeaks,
    Stream<void>? interruptions,
  }) : _extractPeaks = extractPeaks ?? audio_peaks.extractPeaks,
       _readPeaks = readPeaks ?? audio_peaks.readPeaks,
       _writePeaks = writePeaks ?? audio_peaks.writePeaks,
       _appLifecycleState = appLifecycle.state,
       // Interruptions are handled here, not by the player: it would resume
       // the clip by itself once a call ends.
       _player = player ?? AudioPlayer(handleInterruptions: false),
       _setupAudioSession = setupAudioSession ?? _defaultSetupAudioSession,
       _releaseAudioRoute = releaseAudioRoute ?? _defaultReleaseAudioRoute {
    _appLifecycleState.addListener(_onAppLifecycleStateChanged);
    _playerStateSub = _player.playerStateStream.listen(_onPlayerStateChanged);
    _interruptionSub = (interruptions ?? _defaultInterruptions()).listen((_) => _onInterrupted());
  }

  /// A call, another app taking the sound, headphones pulled out: the
  /// moments the clip has to stop. Their ends are not listened to - the clip
  /// is not resumed for the user, who resumes it when they want to.
  static Stream<void> _defaultInterruptions() async* {
    final session = await AudioSession.instance;
    yield* StreamGroup.merge<void>([
      session.interruptionEventStream.where(stopsClip),
      session.becomingNoisyEventStream,
    ]);
  }

  /// Whether [event] takes the sound away from the clip. A short sound that
  /// only asks the others to duck - a notification chime, a navigation
  /// prompt - plays over the clip and does not stop it: Android hands it to
  /// a speech player rather than ducking speech itself, and a clip paused for
  /// every chime would wait for the user each time.
  @visibleForTesting
  static bool stopsClip(AudioInterruptionEvent event) => event.begin && event.type != AudioInterruptionType.duck;

  void _onInterrupted() => unawaited(pause());

  /// Whether this service put Android's audio mode into communication, so
  /// only a mode it set itself is put back.
  static bool _inCommunicationMode = false;

  static Future<void> _defaultSetupAudioSession(AudioPlaybackRoute route) async {
    final session = await AudioSession.instance;
    switch (route) {
      case AudioPlaybackRoute.loudspeaker:
        // A ducking sound comes to the app as a duck, not as a pause.
        await session.configure(const AudioSessionConfiguration.speech().copyWith(androidWillPauseWhenDucked: false));
        await _defaultReleaseAudioRoute();
      case AudioPlaybackRoute.earpiece:
        // A voice-call stream is what both systems route to the earpiece: on
        // iOS a play-and-record session without "default to speaker", on
        // Android the voice communication usage in the communication mode.
        await session.configure(
          const AudioSessionConfiguration(
            avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
            avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.allowBluetooth,
            avAudioSessionMode: AVAudioSessionMode.defaultMode,
            androidAudioAttributes: AndroidAudioAttributes(
              contentType: AndroidAudioContentType.speech,
              usage: AndroidAudioUsage.voiceCommunication,
            ),
            androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
            androidWillPauseWhenDucked: false,
          ),
        );
        if (Platform.isAndroid) {
          final manager = AndroidAudioManager();
          await manager.setMode(AndroidAudioHardwareMode.inCommunication);
          await manager.setSpeakerphoneOn(false);
          _inCommunicationMode = true;
        }
    }
  }

  static Future<void> _defaultReleaseAudioRoute() async {
    if (!_inCommunicationMode) return;
    _inCommunicationMode = false;
    await AndroidAudioManager().setMode(AndroidAudioHardwareMode.normal);
  }

  final ValueListenable<AppLifecycleState?> _appLifecycleState;
  final AudioPlayer _player;
  final Future<void> Function(AudioPlaybackRoute route) _setupAudioSession;
  final Future<void> Function() _releaseAudioRoute;
  final Future<audio_peaks.ReadPeaks?> Function(File audio) _extractPeaks;
  final Future<List<double>?> Function(File file) _readPeaks;
  final Future<void> Function(File file, List<double> peaks) _writePeaks;
  final Map<String, List<double>> _peaks = {};
  final Set<String> _peaksAsked = {};
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<void>? _interruptionSub;

  String? _activeId;
  AudioClipCaption? _activeCaption;

  bool _lastPlaying = false;
  bool _isLoading = false;

  /// Whether the active clip's source is still being fetched or loaded: a
  /// press on it then is not a resume of what the player held before.
  bool _sourcePending = false;
  bool _playedOut = false;
  Object? _error;
  final _loadingDebounce = Debounce(const Duration(milliseconds: 200));
  int _generation = 0;
  bool _disposed = false;
  AudioPlaybackRoute _route = AudioPlaybackRoute.loudspeaker;
  double _speed = 1;

  /// The speeds [cycleSpeed] steps through, in that order.
  static const speeds = [1.0, 1.5, 2.0];

  String? get activeId => _activeId;
  bool get isLoading => _isLoading;
  Object? get error => _error;
  AudioPlayer get player => _player;

  bool get isPlaying => _player.playing;

  /// What the active clip is, for a view away from its row; null without an
  /// active clip or when its screen gave none.
  AudioClipCaption? get activeCaption => _activeCaption;

  /// Where clips are heard; it stays for the session, across clips.
  AudioPlaybackRoute get route => _route;

  /// The playback speed; it stays for the session, across clips.
  double get speed => _speed;

  /// The loudness of clip [id] along its length, known once its recording has
  /// been on the phone; null until then.
  List<double>? peaksOf(String id) => _peaks[id];

  /// Reads the peaks kept for clip [id] by an earlier play, once, so a row
  /// that is not playing shows its waveform too; listeners hear when they
  /// arrive. Nothing is read without a [cacheBasePath], where they are kept.
  void loadPeaks({required String id, required Uri uri, String? cacheBasePath, String? cacheKey}) =>
      _loadKeptPeaks(id, _peaksFileFor(cacheBasePath: cacheBasePath, uri: uri, cacheKey: cacheKey));

  /// [loadPeaks] for a clip played with [playFetched], from the [peaksFile]
  /// it was given.
  void loadKeptPeaks({required String id, required File peaksFile}) => _loadKeptPeaks(id, peaksFile);

  void _loadKeptPeaks(String id, File? file) {
    if (_peaks.containsKey(id) || !_peaksAsked.add(id)) return;
    if (file == null) return;
    unawaited(
      _readPeaks(file).then((peaks) {
        if (peaks == null || _disposed) return;
        _peaks[id] = peaks;
        notifyListeners();
      }),
    );
  }

  File? _peaksFileFor({required String? cacheBasePath, required Uri uri, required String? cacheKey}) {
    final recording = resolveCacheFile(cacheBasePath: cacheBasePath, uri: uri, cacheKey: cacheKey);
    return recording == null ? null : audio_peaks.peaksFileOf(recording);
  }

  /// Reads the peaks of clip [id] once its recording is complete on the
  /// phone, and keeps them for the next time. [length] is how long the
  /// player found the clip to be.
  Future<void> _collectPeaks(String id, AudioSource source, File? keepIn, {required Duration? length}) async {
    if (_peaks.containsKey(id)) return;
    try {
      final File recording;
      switch (source) {
        case UriAudioSource(:final uri) when uri.isScheme('file'):
          recording = File(uri.toFilePath());
        // ignore: experimental_member_use
        case LockCachingAudioSource():
          await source.downloadProgressStream.firstWhere((progress) => progress >= 1);
          recording = await source.cacheFile;
        default:
          return;
      }
      final read = await _extractPeaks(recording);
      if (read == null || read.peaks.isEmpty || _disposed) return;
      // A download is reported whole a moment before its last bytes are on
      // the phone, so the first read can cover only the start of the
      // message, stretched over the whole waveform. Such peaks are not kept;
      // the next play reads the recording again.
      if (length == null || read.length < length * 0.95) {
        _logger.info('Waveform of $id read ${read.length} of $length; not kept');
        return;
      }
      final peaks = read.peaks;
      _peaks[id] = peaks;
      notifyListeners();
      if (keepIn != null) await _writePeaks(keepIn, peaks);
    } catch (e, s) {
      _logger.info('No waveform for $id', e, s);
    }
  }

  /// Whether the active clip has played to its end; it is still held and can
  /// be played again.
  bool get hasPlayedOut => _activeId != null && _playedOut;

  /// Whether the player holds a message that was started and has not played
  /// to the end: playing, loading, paused, or cut short by the app going to
  /// the background. A message that played out is still held - it can be
  /// played again - but nobody is in the middle of it.
  bool get isMidMessage => _activeId != null && _error == null && !_playedOut;

  void _onAppLifecycleStateChanged() {
    if (_appLifecycleState.value != AppLifecycleState.paused) return;
    // A clip still on its way would start playing in the background once it
    // arrives: it is dropped instead, and played again from its row.
    if (_sourcePending) {
      unawaited(stop());
      return;
    }
    _player.stop();
    _releaseRoute();
  }

  /// Hears clips on [route] from now on, the one playing included.
  Future<void> setRoute(AudioPlaybackRoute route) async {
    if (route == _route) return;
    _route = route;
    notifyListeners();
    if (_activeId != null && _error == null && !_playedOut) {
      await _takeRoute(route);
    } else {
      await _releaseRoute();
    }
  }

  /// Moves to the next of [speeds], from the last one back to the first.
  Future<void> cycleSpeed() {
    _speed = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    notifyListeners();
    return _player.setSpeed(_speed);
  }

  /// The route is set up and given back in the order asked, one step after
  /// the other: a close right behind the earpiece switch would otherwise give
  /// the route back before the switch had taken it, and the switch would then
  /// leave Android in the communication mode with nothing playing.
  Future<void>? _routeSteps;

  Future<void> _inTurn(Future<void> Function() step) {
    final before = _routeSteps;
    final done = before == null ? step() : before.then((_) => step());
    final steps = done.then<void>((_) {}, onError: (Object _) {});
    _routeSteps = steps;
    // Once the last step is through, the next one starts at once.
    unawaited(
      steps.then((_) {
        if (identical(_routeSteps, steps)) _routeSteps = null;
      }),
    );
    return done;
  }

  Future<void> _takeRoute(AudioPlaybackRoute route) => _inTurn(() => _setupAudioSession(route));

  /// Gives the system's audio mode back once nothing is heard, so the
  /// earpiece route does not outlive the clip.
  Future<void> _releaseRoute() async {
    try {
      await _inTurn(_releaseAudioRoute);
    } catch (e, s) {
      _logger.warning('Could not release the audio route', e, s);
    }
  }

  /// Plays the clip [id] from [uri], or resumes it if it is the active one.
  ///
  /// [caption] is what a view away from the row says about the clip.
  Future<void> play({
    required String id,
    required Uri uri,
    Map<String, String>? headers,
    String? cacheBasePath,
    String? cacheKey,
    bool isLocal = false,
    AudioClipCaption? caption,
  }) => _play(
    id: id,
    caption: caption,
    load: () =>
        _buildSource(uri: uri, headers: headers, cacheBasePath: cacheBasePath, cacheKey: cacheKey, isLocal: isLocal),
    keepPeaksIn: _peaksFileFor(cacheBasePath: cacheBasePath, uri: uri, cacheKey: cacheKey),
  );

  /// Plays the clip [id] from the file [fetch] brings to the phone, or
  /// resumes it if it is the active one. The clip is loading while the file
  /// comes - a recording the server sends whole rather than streams - and its
  /// waveform is kept in [peaksFile] once read.
  Future<void> playFetched({
    required String id,
    required Future<File> Function() fetch,
    required File peaksFile,
    AudioClipCaption? caption,
  }) =>
      _play(id: id, caption: caption, load: () async => AudioSource.file((await fetch()).path), keepPeaksIn: peaksFile);

  Future<void> _play({
    required String id,
    required AudioClipCaption? caption,
    required Future<AudioSource> Function() load,
    required File? keepPeaksIn,
  }) async {
    _activeCaption = caption;
    // Resume same track -- but fall through if previous attempt left an error.
    if (_activeId == id && _error == null) {
      if (!_player.playing && !_isLoading && !_sourcePending) await resume();
      return;
    }

    final switching = _activeId != null && _activeId != id;
    final generation = ++_generation;

    _activeId = id;
    _playedOut = false;
    _error = null;
    // Show the player UI immediately (optimistic); only show loading spinner
    // if setAudioSource takes longer than the debounce threshold (e.g. slow network).
    // This prevents a blink on cached audio where loading is near-instant.
    _loadingDebounce.schedule(() {
      if (_generation == generation) {
        _isLoading = true;
        notifyListeners();
      }
    });
    _sourcePending = true;
    notifyListeners();

    try {
      // The clip held before goes silent at once: its row no longer shows it,
      // and the new one may take a download before it plays.
      if (switching) await _player.stop();
      if (_generation != generation) return;

      await _takeRoute(_route);
      if (_generation != generation) return;

      final source = await load();
      if (_generation != generation) return;

      await _player.setAudioSource(source);
      if (_generation != generation) return;
      _sourcePending = false;
      unawaited(_collectPeaks(id, source, keepPeaksIn, length: _player.duration));

      _loadingDebounce.cancel();
      if (_isLoading) {
        _isLoading = false;
        notifyListeners();
      }
      await _player.play();
    } catch (e, s) {
      if (_generation != generation) return;
      _logger.warning('Playback error for $id', e, s);
      _loadingDebounce.cancel();
      _isLoading = false;
      _sourcePending = false;
      _error = e;
      _player.stop();
      notifyListeners();
    }
  }

  /// Stops playback and clears the active track: a close, or the active
  /// clip disappearing from the list that showed it (deleted
  /// locally or remotely).
  Future<void> stop() async {
    _generation++;
    _loadingDebounce.cancel();
    _activeId = null;
    _activeCaption = null;
    _error = null;
    _isLoading = false;
    _sourcePending = false;
    notifyListeners();
    await _player.stop();
    await _releaseRoute();
  }

  Future<void> pause() => _player.pause();

  Future<void> resume() async {
    _playedOut = false;
    await _takeRoute(_route);
    await _player.play();
  }

  void seek(Duration position) => _player.seek(position);

  Future<AudioSource> _buildSource({
    required Uri uri,
    required Map<String, String>? headers,
    required String? cacheBasePath,
    required String? cacheKey,
    required bool isLocal,
  }) async {
    if (isLocal) return AudioSource.uri(uri);

    // No stable caching alternative exists in just_audio (0.10.5).
    // LockCachingAudioSource is the only built-in caching API and has been actively maintained since 2020.
    // ignore: experimental_member_use
    if (Platform.isIOS) return LockCachingAudioSource(uri, headers: headers);

    if (cacheBasePath != null) {
      await Directory(cacheBasePath).create(recursive: true);
    }
    final cacheFile = resolveCacheFile(cacheBasePath: cacheBasePath, uri: uri, cacheKey: cacheKey);
    // ignore: experimental_member_use
    return LockCachingAudioSource(uri, headers: headers, cacheFile: cacheFile);
  }

  @visibleForTesting
  File? resolveCacheFile({required String? cacheBasePath, required Uri uri, required String? cacheKey}) {
    if (cacheBasePath == null) return null;
    final rawKey = cacheKey ?? uri.pathSegments.where((s) => s.isNotEmpty).join('_');
    if (rawKey.isEmpty) return null;
    // Prevent path traversal from server-provided cacheKey values: strip path
    // separators, and reject the special directory names `.`/`..` which would
    // otherwise escape cacheBasePath via path.join even without a separator.
    final key = rawKey.replaceAll(RegExp(r'[/\\]'), '_');
    if (key == '.' || key == '..') return null;
    return File(path.join(cacheBasePath, key));
  }

  void _onPlayerStateChanged(PlayerState state) {
    if (state.processingState == ProcessingState.completed) {
      _player.stop();
      _player.seek(Duration.zero);
      if (!_playedOut) {
        _playedOut = true;
        notifyListeners();
        _releaseRoute();
      }
    }
    // The play/pause control reads `isPlaying`, and pause() / resume() alone
    // rebuild nothing: without this the button keeps offering the action it
    // has already performed until some other event repaints it.
    if (state.playing != _lastPlaying) {
      _lastPlaying = state.playing;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _appLifecycleState.removeListener(_onAppLifecycleStateChanged);
    _loadingDebounce.dispose();
    _playerStateSub?.cancel();
    _interruptionSub?.cancel();
    _player.stopAndDispose();
    _releaseRoute();
    super.dispose();
  }
}
