import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:logging/logging.dart';

import 'frame_analysis_worker.dart';

final _logger = Logger('RemoteFrameProbe');

/// Watches the remote video of a call and answers one question: does it show
/// a picture right now, or only black or empty frames?
///
/// A far side can announce video and send nothing worth showing - a muted
/// camera delivering black, a track that has not started yet - and the only
/// way to know is to look at a frame. The probe captures one from the first
/// video track of [stream] every [interval] and has [FrameAnalysisWorker]
/// judge it off the UI thread; [renderable] is the verdict, and listeners hear
/// when it changes.
///
/// The verdict belongs to the track it was taken from and to no other. A
/// track is replaced by a new call, by a renegotiation within the same call,
/// or removed altogether - and a stream keeps its identity while its tracks
/// come and go, so the track is checked on every probe, not only when [stream]
/// is set. Whenever the current track is not the probed one, the verdict is
/// forgotten and the picture starts over as unprobed; an answer that arrives
/// about a track no longer current is dropped, and the current one is probed
/// at once rather than after the usual pause. The optimistic answer to a
/// capture that failed is treated the same - it is most often the old stream
/// closing after the call moved on.
///
/// A capture that times out tells nothing new: no frame came, so the verdict
/// stays what it was - a track that has shown nothing yet stays off, one that
/// showed a picture keeps it. A capture that fails otherwise counts as a
/// picture: the probe exists to catch black, not to second-guess errors.
///
/// [forget] drops the verdict while the track stays: when the far side says
/// its picture is back after it sent none, what was judged before says nothing
/// about what comes now, and the picture waits for a frame of its own.
///
/// Where frames cannot be analysed (see [FrameAnalysisWorker.isSupported])
/// nothing is ever probed and [renderable] stays true: the video is shown
/// rather than hidden for the whole call.
class RemoteFrameProbe extends ChangeNotifier {
  RemoteFrameProbe({
    FrameAnalysisWorker? worker,
    this.interval = const Duration(seconds: 1),
    this.captureTimeout = const Duration(seconds: 10),
  }) : _worker = worker ?? FrameAnalysisWorker();

  /// What [renderable] is before any frame has been probed, whenever the
  /// track changes and after [forget]: nothing to show, unless nothing can be
  /// analysed.
  static const bool showsUnprobed = !FrameAnalysisWorker.isSupported;

  /// How long after a verdict the next frame is looked at.
  final Duration interval;

  /// How long one capture may wait for a frame. Past it the capture tells
  /// nothing new: the verdict stays and the next one follows after [interval].
  final Duration captureTimeout;

  final FrameAnalysisWorker _worker;

  MediaStream? _stream;
  MediaStreamTrack? _probedTrack;
  bool _renderable = showsUnprobed;
  Timer? _timer;
  bool _disposed = false;

  /// Counts the [forget]s: an answer to a capture started before the last one is dropped.
  int _generation = 0;

  /// Whether a capture is being taken or judged now.
  bool _probing = false;

  /// Whether the last frame judged on the current track had something in it.
  bool get renderable => _renderable;

  /// The track the current verdict was taken on, if any.
  @visibleForTesting
  MediaStreamTrack? get probedTrack => _probedTrack;

  /// The stream to watch - the remote stream of the call on screen. Hand over
  /// the new one whenever that call changes; a change of track inside the
  /// same stream needs no call, the next probe notices it.
  set stream(MediaStream? value) {
    _stream = value;
    _forgetIfTrackChanged();
  }

  /// Starts the worker and the first probe. Once, after construction.
  void start() {
    _worker.start();
    _schedule(Duration.zero);
  }

  /// Drops the verdict on the current track: the picture is off until a frame
  /// taken from now on shows something. A capture in flight is dropped when it
  /// answers and the track probed again at once; otherwise it is probed now.
  void forget() {
    _generation++;
    _probedTrack = null;
    _setRenderable(showsUnprobed, reason: 'forgotten');
    if (!_probing) _schedule(Duration.zero);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _worker.dispose();
    super.dispose();
  }

  MediaStreamTrack? get _currentTrack {
    final tracks = _stream?.getVideoTracks();
    return (tracks == null || tracks.isEmpty) ? null : tracks.first;
  }

  /// Drops the verdict if it is about a track other than the current one.
  void _forgetIfTrackChanged() {
    if (_currentTrack == _probedTrack) return;
    _probedTrack = null;
    _setRenderable(showsUnprobed, reason: 'track changed');
  }

  void _setRenderable(bool value, {required String reason}) {
    if (_renderable == value) return;
    _renderable = value;
    _logger.fine('$reason: renderable=$_renderable');
    notifyListeners();
  }

  void _schedule(Duration delay) {
    if (_disposed || !FrameAnalysisWorker.isSupported) return;
    _timer?.cancel();
    _timer = Timer(delay, _probe);
  }

  Future<void> _probe() async {
    if (_disposed) return;

    final track = _currentTrack;
    _forgetIfTrackChanged();
    if (track == null) {
      _schedule(interval);
      return;
    }

    final startTime = DateTime.now();
    final generation = _generation;
    bool? renderable;
    _probing = true;
    try {
      renderable = !await _isFrameBlackOrEmpty(track).timeout(captureTimeout);
    } on TimeoutException {
      // No frame came: nothing new to judge, the verdict stays.
      renderable = null;
    } catch (_) {
      // A frame that could not be captured or analysed is shown rather than
      // hidden: the probe exists to catch black, not to second-guess errors.
      renderable = true;
    } finally {
      _probing = false;
    }
    final elapsed = DateTime.now().difference(startTime);

    if (_disposed) return;
    if (_currentTrack != track || _generation != generation) {
      _logger.fine('probe done in ${elapsed.inMilliseconds}ms, dropped: the track or its verdict is no longer current');
      _schedule(Duration.zero);
      return;
    }
    if (renderable == null) {
      _logger.fine('probe timed out after ${elapsed.inMilliseconds}ms: no frame, renderable=$_renderable stays');
      _schedule(interval);
      return;
    }

    _probedTrack = track;
    _setRenderable(renderable, reason: 'probe done in ${elapsed.inMilliseconds}ms');
    _schedule(interval);
  }

  Future<bool> _isFrameBlackOrEmpty(MediaStreamTrack track) async {
    final frame = await track.captureFrame();
    return _worker.analyzeFrame(frame.asUint8List());
  }
}
