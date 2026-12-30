import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:logging/logging.dart';
import 'package:video_player/video_player.dart';

import 'package:webtrit_phone/environment_config.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

final _logger = Logger('AttachmentMediaPlayer');

/// Makes the player of [attachment], a video or a sound, whose files [attachmentsRepository] gives.
typedef AttachmentMediaPlayerFactory = AttachmentMediaPlayer Function(
  MessageAttachment attachment,
  AttachmentsRepository attachmentsRepository,
);

/// Plays one attachment, a video or a sound: the one class a screen plays an
/// attachment through, so how it reaches the screen - from its file, from its
/// link, or through the player's own cache, which plays and keeps in one
/// download - is decided here and nowhere else. A video is shown by its
/// viewer; a sound is played by the player of the sounds of a screen
/// (`AttachmentPlaybackController`), which holds one of these at a time.
///
/// It tells its listeners of every change of what a screen shows: whether it
/// is ready, playing or waiting for data, where it is and how long it lasts,
/// and the failure it ended in.
abstract class AttachmentMediaPlayer extends ChangeNotifier {
  AttachmentMediaPlayer();

  /// The player the build is set to use ([EnvironmentConfig.ATTACHMENT_MEDIA_PLAYBACK]).
  factory AttachmentMediaPlayer.of(MessageAttachment attachment, AttachmentsRepository attachmentsRepository) {
    return switch (EnvironmentConfig.ATTACHMENT_MEDIA_PLAYBACK) {
      'caching' => CachingAttachmentMediaPlayer(attachment, attachmentsRepository),
      _ => StreamingAttachmentMediaPlayer(attachment, attachmentsRepository),
    };
  }

  /// It can be shown and played.
  bool get isReady;
  bool get isPlaying;

  /// It waits for data to go on.
  bool get isBuffering;

  /// It played to its end and rests there; [play] starts it over.
  bool get isEnded;
  Duration get position;

  /// How long it lasts; null until it is ready.
  Duration? get duration;

  /// Width over height of the picture; null until it is ready.
  double? get aspectRatio;

  /// Whether what is played has a picture. A sound alone may come in the
  /// container of a video - the sound of an MMS in a 3GP or MP4 file, which
  /// the core cannot tell from a video by its first bytes - and is then an
  /// attachment of the video kind with nothing to show. True until it is
  /// ready: only the open file tells.
  bool get hasPicture;

  /// Why it cannot be played; null while it can.
  Object? get error;

  /// Gets it ready, and plays it when [autoPlay]. Called again after a
  /// failure, it tries anew.
  Future<void> open({bool autoPlay = true});

  Future<void> play();

  Future<void> pause();

  Future<void> seek(Duration position);

  /// Plays at [speed] times the recorded one from now on, and once it is
  /// ready when it is not yet.
  Future<void> setSpeed(double speed);

  /// The picture of a video, to be placed by the screen; an empty box
  /// until it is ready.
  Widget buildView(BuildContext context);
}

/// Plays the attachment from its file when the device has it, else from its link
/// as it comes, keeping nothing: one played so is downloaded again the
/// next time, until the user saves it.
///
/// A link lives an hour. When the source fails while it is played from a
/// link - the link ran out in the middle of a long one, or access changed -
/// a new link is asked for once and it goes on from where it was.
class StreamingAttachmentMediaPlayer extends AttachmentMediaPlayer {
  StreamingAttachmentMediaPlayer(this._attachment, this._attachmentsRepository);

  final MessageAttachment _attachment;
  final AttachmentsRepository _attachmentsRepository;

  VideoPlayerController? _controller;
  Object? _error;
  bool _fromLink = false;

  /// Where the player was when a new link was last asked for: another one
  /// is asked for only after it has gone on from there, so a source
  /// that fails for another reason does not turn into a loop of requests.
  Duration? _reopenedAt;

  /// Where it was last seen playing well. The value a failed player
  /// reports is reset - position zero - so it goes on from here.
  Duration _lastPosition = Duration.zero;
  bool _opening = false;
  bool _disposed = false;
  double _speed = 1;

  VideoPlayerValue? get _value => _controller?.value;

  @override
  bool get isReady => _value?.isInitialized ?? false;

  @override
  bool get isPlaying => _value?.isPlaying ?? false;

  @override
  bool get isBuffering => _opening || (_value?.isBuffering ?? false);

  @override
  bool get isEnded => _value?.isCompleted ?? false;

  @override
  Duration get position => _value?.position ?? Duration.zero;

  @override
  Duration? get duration => isReady ? _value!.duration : null;

  @override
  double? get aspectRatio => isReady ? _value!.aspectRatio : null;

  @override
  bool get hasPicture => !isReady || !_value!.size.isEmpty;

  @override
  Object? get error => _error;

  @override
  Future<void> open({bool autoPlay = true}) {
    _reopenedAt = null;
    _lastPosition = Duration.zero;
    return _open(at: Duration.zero, play: autoPlay, freshLink: false);
  }

  Future<void> _open({required Duration at, required bool play, required bool freshLink}) async {
    if (_opening || _disposed) return;
    _opening = true;
    _error = null;
    notifyListeners();

    try {
      // A link the source refuses is asked for anew once: it may have run
      // out on the way, or the access may have changed since it was given.
      for (var fresh = freshLink; ; fresh = true) {
        await _close();
        try {
          await _start(at: at, play: play, freshLink: fresh);
          return;
        } catch (e) {
          // Never the link itself: its query is the access to the file.
          _logger.warning('An attachment did not open in its player: ${e.runtimeType}');
          if (_disposed) return;
          if (!_fromLink || fresh) {
            _error = e;
            return;
          }
        }
      }
    } finally {
      _opening = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _start({required Duration at, required bool play, required bool freshLink}) async {
    final file = await _attachmentsRepository.playable(_attachment);
    // Closed while the file was looked up: a player made now would be left open.
    if (_disposed) return;
    final VideoPlayerController controller;
    if (file != null) {
      _fromLink = false;
      controller = VideoPlayerController.file(file);
    } else {
      _fromLink = true;
      final link = await _attachmentsRepository.linkOf(_attachment.id, fresh: freshLink);
      // Closed while the link was asked for: a player made now would read
      // through the cache with nobody left to release it.
      if (_disposed) return;
      if (link == null) throw StateError('The attachment has no file to play');
      controller = await _linkController(link);
    }
    if (_disposed) {
      await controller.dispose();
      return;
    }
    _controller = controller;
    await controller.initialize();
    if (_disposed) return;
    controller.addListener(_onValue);
    _onReady();
    if (at > Duration.zero) await controller.seekTo(at);
    // A player opened anew - another link, a retry - keeps the speed asked for.
    if (_speed != 1) await controller.setPlaybackSpeed(_speed);
    if (play) await controller.play();
  }

  /// The player of [link], the link of the file of the attachment.
  Future<VideoPlayerController> _linkController(Uri link) async => VideoPlayerController.networkUrl(link);

  /// The attachment has just opened, from its file or its link.
  void _onReady() {}

  /// The player [controller] of the attachment is closed for good.
  Future<void> _release(VideoPlayerController? controller) async => controller?.dispose();

  Future<void> _close() async {
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_onValue);
    await controller?.dispose();
  }

  void _onValue() {
    final value = _value;
    if (value == null || _disposed) return;
    if (!value.hasError && value.isInitialized) _lastPosition = value.position;
    if (value.hasError && _error == null && !_opening) {
      final at = _lastPosition;
      final wentOn = _reopenedAt == null || at > _reopenedAt!;
      if (_fromLink && wentOn) {
        _reopenedAt = at;
        unawaited(_open(at: at, play: true, freshLink: true));
        return;
      }
      _error = StateError('The attachment stopped playing');
    }
    notifyListeners();
  }

  @override
  Future<void> play() async {
    final controller = _controller;
    if (controller == null || !isReady) return;
    // Played to its end, it starts over.
    if (controller.value.isCompleted) await controller.seekTo(Duration.zero);
    await controller.play();
  }

  @override
  Future<void> pause() async => _controller?.pause();

  @override
  Future<void> seek(Duration position) async => _controller?.seekTo(position);

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    if (isReady) await _controller?.setPlaybackSpeed(speed);
  }

  @override
  Widget buildView(BuildContext context) {
    final controller = _controller;
    if (controller == null || !isReady) return const SizedBox.shrink();
    return VideoPlayer(controller);
  }

  @override
  void dispose() {
    _disposed = true;
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_onValue);
    unawaited(_release(controller));
    super.dispose();
  }
}

/// Plays the attachment as [StreamingAttachmentMediaPlayer] does, and keeps it in
/// the same download: one not on the device is read from its link
/// through the player's own cache ([AttachmentsRepository.playerCacheHeaders]),
/// under the id of the attachment, so that what was played stays on the
/// device whatever link it came by - a fresh link after the old one ran out
/// goes on from what is kept - and once all of it is there it becomes the
/// file of the attachment, the same as a download.
///
/// When the whole file is there is told by the cache, not guessed here: it is
/// asked when the player has loaded to the end, when it has played to
/// its end, as it opens - the last run may have ended before it was asked -
/// and when the player closes. A player passes by the bytes it has no use
/// for, so after it has read to the end the few it left are fetched to make
/// the file whole ([AttachmentsRepository.keepStreamed]). One played in part, or skipped through,
/// keeps the parts that were read, for the next time; the cache drops what
/// was used longest ago.
///
/// Where the platform's player has no such cache it plays as the streaming one
/// does and keeps nothing.
class CachingAttachmentMediaPlayer extends StreamingAttachmentMediaPlayer {
  CachingAttachmentMediaPlayer(super.attachment, super.attachmentsRepository);

  /// How far before the end a load counts as to the end: the player reports
  /// what it has loaded in steps, and the cache is the one that knows.
  static const _endSlack = Duration(seconds: 1);

  bool _keeping = false;
  bool _kept = false;

  /// The headers of the player's cache, asked once for the life of this
  /// player: the repository counts it as reading the attachment until
  /// [_release], however many links it opens meanwhile.
  Future<Map<String, String>?>? _headers;

  /// The loaded length the cache was last asked at, so that it is asked once
  /// for each, not at every tick of the position.
  Duration? _askedAt;
  bool _askedAtEnd = false;

  @override
  Future<VideoPlayerController> _linkController(Uri link) async {
    final headers = await (_headers ??= _attachmentsRepository.playerCacheHeaders(_attachment.id));
    return VideoPlayerController.networkUrl(link, httpHeaders: headers ?? const {});
  }

  @override
  void _onReady() {
    _askedAt = null;
    _askedAtEnd = false;
    // Only whether it is whole already: the player has read nothing yet.
    if (_fromLink) _keep(fillGaps: false);
  }

  @override
  void _onValue() {
    super._onValue();
    final value = _value;
    if (value == null || !value.isInitialized || !_fromLink || _kept || _disposed) return;
    if (value.isCompleted && !_askedAtEnd) {
      _askedAtEnd = true;
      _keep();
      return;
    }
    final loaded = value.buffered.isEmpty ? null : value.buffered.last.end;
    if (loaded != null && loaded != _askedAt && loaded >= value.duration - _endSlack) {
      _askedAt = loaded;
      _keep();
    }
  }

  void _keep({bool fillGaps = true}) {
    if (_keeping || _kept) return;
    _keeping = true;
    unawaited(
      _attachmentsRepository
          .keepStreamed(_attachment.id, fillGaps: fillGaps)
          .then((file) => _kept = file != null)
          .catchError((Object _) => false)
          .whenComplete(() => _keeping = false),
    );
  }

  @override
  Future<void> _release(VideoPlayerController? controller) async {
    // Closed first: the player writes the last piece it read into the cache
    // as it closes, and the file is made only of what is there.
    await super._release(controller);
    // Played from its file, it read nothing through the cache. The headers
    // are awaited first: asked for just before the close, they count this
    // player as a reader only once they come, and the release must follow.
    final headers = _headers;
    if (headers == null || await headers == null) return;
    await _attachmentsRepository.releaseStreamed(_attachment.id, readToEnd: _askedAtEnd || _askedAt != null);
  }
}
