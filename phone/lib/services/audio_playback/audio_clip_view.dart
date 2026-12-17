import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/utils/utils.dart';

import 'audio_playback_service.dart';

/// The player of one clip in its row - a voicemail message, a recorded call -
/// the kit's [AudioClip] fed by the session's [AudioPlaybackService].
///
/// The clip the service holds is drawn in the full variant, with both times;
/// every other one is compact, with its length. Its speed and loudspeaker are
/// on the mini player. Nothing here
/// plays: the row reads the service and asks it to play, pause or seek, so
/// one clip plays at a time across the whole app. Where the clip comes from
/// is the list's business, given as [onPlay] and [onLoadPeaks].
class AudioClipView extends StatelessWidget {
  const AudioClipView({
    required this.id,
    required this.labels,
    required this.positionValue,
    required this.onPlay,
    required this.onLoadPeaks,
    super.key,
    this.length,
    this.buttonIdentifier,
    this.retryIdentifier,
    this.leadingWidth = AudioPlayButton.defaultSide,
    this.trackGap = AudioClip.defaultTrackGap,
  });

  /// The clip's id in the service.
  final String id;

  final AudioClipLabels labels;

  /// A position in words, for the waveform slider: `12 seconds of 42`.
  final String Function(String position, String duration) positionValue;

  /// Asks [service] to play the clip.
  final void Function(AudioPlaybackService service) onPlay;

  /// Asks [service] for the waveform an earlier play kept.
  final void Function(AudioPlaybackService service) onLoadPeaks;

  /// How long the clip is, as the list knows it; null when it does not. Shown
  /// before the recording is loaded, which is before anybody has pressed play
  /// - the moment a person decides what to listen to.
  final Duration? length;

  final String? buttonIdentifier;

  /// The id of the button while it offers to try again.
  final String? retryIdentifier;

  /// See [AudioClip.leadingWidth]: the row's avatar column.
  final double leadingWidth;

  /// See [AudioClip.trackGap]: from the avatar column to the row's text.
  final double trackGap;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<AudioPlaybackService>();
    // Once read, the waveform of a clip played before shows on its row
    // whether it plays or not.
    onLoadPeaks(service);
    final active = service.activeId == id;
    final status = !active ? AudioClipStatus.idle : _statusOf(service);

    final started = active && (status == AudioClipStatus.playing || status == AudioClipStatus.paused);
    final known = _lengthOf(service, status);
    // One tree in every status: a row that starts playing keeps its clip
    // rather than having it made anew, so the button keeps its focus.
    return Semantics(
      // The length belongs to the clip, so it is said with the clip - on its
      // row, whatever the player is doing - and not only by a slider that
      // exists once playback has started.
      label: known == null ? null : spokenDuration(context.l10n, known),
      child: StreamBuilder<Duration>(
        stream: started ? service.player.positionStream : null,
        builder: (context, snapshot) =>
            _clip(context, service, status, started ? snapshot.data ?? Duration.zero : Duration.zero),
      ),
    );
  }

  /// Once the recording is loaded its own length is the true one; until then,
  /// and for every clip but the active one, the listed length.
  Duration? _lengthOf(AudioPlaybackService service, AudioClipStatus status) {
    final loaded = switch (status) {
      AudioClipStatus.playing || AudioClipStatus.paused || AudioClipStatus.ended => service.player.duration,
      AudioClipStatus.idle || AudioClipStatus.loading || AudioClipStatus.error => null,
    };
    return loaded ?? length;
  }

  static AudioClipStatus _statusOf(AudioPlaybackService service) {
    if (service.isLoading) return AudioClipStatus.loading;
    if (service.error != null) return AudioClipStatus.error;
    if (service.isPlaying) return AudioClipStatus.playing;
    if (service.hasPlayedOut) return AudioClipStatus.ended;
    return AudioClipStatus.paused;
  }

  Widget _clip(BuildContext context, AudioPlaybackService service, AudioClipStatus status, Duration position) {
    final l10n = context.l10n;
    final active = service.activeId == id;
    final duration = _lengthOf(service, status);
    final clamped = duration != null && position > duration ? duration : position;

    return AudioClip(
      variant: active ? AudioClipVariant.full : AudioClipVariant.compact,
      status: status,
      labels: labels,
      onPressed: () => _onPressed(context, service, status),
      position: clamped,
      duration: duration,
      peaks: service.peaksOf(id),
      onSeek: service.seek,
      semanticValueOf: duration == null
          ? null
          : (at) => positionValue(spokenDuration(l10n, at), spokenDuration(l10n, duration)),
      buttonIdentifier: status == AudioClipStatus.error ? retryIdentifier : buttonIdentifier,
      leadingWidth: leadingWidth,
      trackGap: trackGap,
    );
  }

  void _onPressed(BuildContext context, AudioPlaybackService service, AudioClipStatus status) {
    switch (status) {
      case AudioClipStatus.playing:
        unawaited(service.pause());
      case AudioClipStatus.paused || AudioClipStatus.idle || AudioClipStatus.ended || AudioClipStatus.error:
        onPlay(service);
      case AudioClipStatus.loading:
        break;
    }
  }
}
