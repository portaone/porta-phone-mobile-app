import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'audio_play_button.dart';
import 'audio_waveform.dart';

/// How much room an [AudioClip] takes.
enum AudioClipVariant {
  /// The clip somebody is listening to: the waveform with the elapsed and
  /// the total time under it. Its speed and loudspeaker are on the
  /// [AudioMiniBar].
  full,

  /// A clip in a list or a bubble: the waveform and one time under it - the
  /// length before it plays, how far it has got while it plays.
  compact,
}

/// Where the clip stands. The button, the waveform and the line of text under
/// it keep their place in every status; only what they show changes, so a
/// row does not jump when playback starts, loads or fails.
enum AudioClipStatus {
  /// Not the active clip: nothing loaded, nothing played.
  idle,

  /// Started and on its way: a ring turns around the button.
  loading,

  playing,

  paused,

  /// Played to its end; the button offers to play it again.
  ended,

  /// Could not be loaded; the button retries and [AudioClipLabels.error] takes
  /// the line under the waveform.
  error,
}

/// The words an [AudioClip] says, from the app's translations: the kit has
/// none of its own.
class AudioClipLabels {
  const AudioClipLabels({
    required this.play,
    required this.pause,
    required this.playAgain,
    required this.retry,
    required this.loading,
    required this.error,
    this.position,
  });

  final String play;
  final String pause;
  final String playAgain;
  final String retry;

  /// Said when loading starts: the button keeps its place, so the focus stays
  /// on it and this is what tells a screen reader user something happens.
  final String loading;

  /// Shown under the waveform when the clip could not be loaded.
  final String error;

  /// What a screen reader calls the waveform slider.
  final String? position;
}

/// One audio clip - a voicemail message, a call recording - as the app shows
/// it everywhere: the play button, the waveform, the time.
///
/// It draws a state and reports presses; it plays nothing. The player is the
/// app's one playback service, and every clip on screen only shows what that
/// service says about it, so one clip is active across the whole app.
class AudioClip extends StatelessWidget {
  const AudioClip({
    super.key,
    required this.variant,
    required this.status,
    required this.labels,
    required this.onPressed,
    this.position = Duration.zero,
    this.duration,
    this.peaks,
    this.onSeek,
    this.semanticValueOf,
    this.buttonIdentifier,
    this.leadingWidth = AudioPlayButton.defaultSide,
    this.trackGap = defaultTrackGap,
  });

  final AudioClipVariant variant;
  final AudioClipStatus status;
  final AudioClipLabels labels;

  /// The press of the play button, whatever it offers in [status]: play,
  /// pause, play again or retry. Null shows it disabled.
  final VoidCallback? onPressed;

  /// Where playback stands; ignored unless the clip is playing or paused.
  final Duration position;

  /// How long the clip is; null while nobody knows, and no time is drawn.
  final Duration? duration;

  /// The waveform of the recording, values from 0 to 1; null draws a dotted
  /// line until the recording has been loaded once.
  final List<double>? peaks;

  /// Moves playback; only the playing or paused clip accepts it.
  final ValueChanged<Duration>? onSeek;

  /// A position in words, for the waveform slider: `12 seconds of 42`.
  final String Function(Duration position)? semanticValueOf;

  final String? buttonIdentifier;

  /// The column the button is centred in. A row that shows an avatar above
  /// the clip passes the avatar's width, so the two circles share one axis
  /// whatever size the theme gives the avatar.
  ///
  /// A column narrower than the button: the clip is laid out [overhangOf]
  /// it before the column, so the button keeps its whole touch target - a
  /// tap only reaches a part inside its parent's bounds.
  final double leadingWidth;

  /// How far the button reaches past each side of a column [leadingWidth]
  /// wide; the clip starts that far before the column.
  static double overhangOf(double leadingWidth) =>
      math.max(0, (AudioPlayButton.touchSideOf(AudioPlayButton.defaultSide) - leadingWidth) / 2);

  /// From [leadingWidth] to the waveform: a row passes the gap
  /// between its avatar and its text, so the waveform starts where the text
  /// does.
  final double trackGap;

  static const defaultTrackGap = 12.0;

  bool get _started => status == AudioClipStatus.playing || status == AudioClipStatus.paused;

  Duration get _shownPosition => _started ? position : Duration.zero;

  AudioPlayButtonAction get _action => switch (status) {
    AudioClipStatus.playing => AudioPlayButtonAction.pause,
    AudioClipStatus.ended => AudioPlayButtonAction.replay,
    AudioClipStatus.error => AudioPlayButtonAction.retry,
    AudioClipStatus.idle || AudioClipStatus.loading || AudioClipStatus.paused => AudioPlayButtonAction.play,
  };

  String get _buttonLabel => switch (status) {
    AudioClipStatus.playing => labels.pause,
    AudioClipStatus.ended => labels.playAgain,
    AudioClipStatus.error => labels.retry,
    AudioClipStatus.loading => labels.loading,
    AudioClipStatus.idle || AudioClipStatus.paused => labels.play,
  };

  @override
  Widget build(BuildContext context) {
    final full = variant == AudioClipVariant.full;
    final button = AudioPlayButton(
      action: _action,
      label: _buttonLabel,
      loading: status == AudioClipStatus.loading,
      onPressed: onPressed,
      identifier: buttonIdentifier,
    );
    final track = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      // Both variants take the same height, so a row that becomes the active
      // one (full) or stops being it (compact) does not move the list.
      spacing: 4,
      children: [
        AudioWaveform(
          position: _shownPosition,
          duration: duration,
          peaks: status == AudioClipStatus.error ? null : peaks,
          onSeek: _started ? onSeek : null,
          height: 32,
          semanticLabel: labels.position,
          semanticValueOf: _started ? semanticValueOf : null,
        ),
        _TextLine(status: status, full: full, position: _shownPosition, duration: duration, error: labels.error),
      ],
    );

    // The column grows by the overhang on both sides, so the button stays
    // centred in it, and the gap gives the overhang back: the waveform starts
    // where it would without it.
    final overhang = overhangOf(leadingWidth);
    final leading = leadingWidth + 2 * overhang;
    final gap = math.max(0.0, trackGap - overhang);
    return Row(
      children: [
        SizedBox(
          width: leading,
          height: AudioPlayButton.touchSideOf(AudioPlayButton.defaultSide),
          child: Center(child: button),
        ),
        SizedBox(width: gap),
        Expanded(child: track),
      ],
    );
  }
}

/// The line under the waveform: the times, or the error in their place.
class _TextLine extends StatelessWidget {
  const _TextLine({
    required this.status,
    required this.full,
    required this.position,
    required this.duration,
    required this.error,
  });

  final AudioClipStatus status;
  final bool full;
  final Duration position;
  final Duration? duration;
  final String error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (status == AudioClipStatus.error) {
      return Text(
        error,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style?.copyWith(color: theme.colorScheme.error),
      );
    }
    final duration = this.duration;
    final started = status == AudioClipStatus.playing || status == AudioClipStatus.paused;
    // Drawn for the eye only: read out, `0:10` is a time of day. The slider
    // says where playback stands in words, the row says the length.
    return ExcludeSemantics(
      child: full
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(formatClipTime(position), style: style),
                if (duration != null) Text(formatClipTime(duration), style: style),
              ],
            )
          : Text(started ? formatClipTime(position) : (duration == null ? '' : formatClipTime(duration)), style: style),
    );
  }
}

/// `0:07`, `12:40`, `1:02:05`: how a clip's times are drawn.
String formatClipTime(Duration time) {
  final hours = time.inHours;
  final minutes = time.inMinutes.remainder(60);
  final seconds = time.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
  return '$minutes:$seconds';
}
