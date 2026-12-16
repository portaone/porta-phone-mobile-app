import 'package:material_ui/material_ui.dart';

import 'audio_clip.dart';
import '../core/semantic_action.dart';

/// The words of an [AudioMiniBar]; the kit holds no translations.
class AudioMiniBarLabels {
  const AudioMiniBarLabels({
    required this.region,
    required this.play,
    required this.pause,
    required this.close,
    required this.speed,
    required this.loudspeaker,
  });

  /// What a screen reader calls the bar as a whole ("Now playing").
  final String region;

  /// The button that resumes the clip.
  final String play;

  /// The button that pauses it.
  final String pause;

  /// The button that stops the clip and hides the bar.
  final String close;

  /// What the speed control is ("Playback speed"); the speed in use is its
  /// value.
  final String speed;

  /// The switch between the loudspeaker and the earpiece ("Speaker").
  final String loudspeaker;
}

/// The clip that plays or is paused, in a bar at the bottom of the toolbar:
/// its buttons set the speed, switch the loudspeaker, pause and resume, and
/// the close stops the clip.
///
/// A thin line along its top shows how far the clip has got; under the title
/// is [subtitle] with the elapsed and the total time, the times always whole. The bar has one height
/// whatever it says, so the content under it does not move while it plays.
class AudioMiniBar extends StatelessWidget {
  const AudioMiniBar({
    super.key,
    required this.title,
    required this.playing,
    required this.labels,
    required this.onPlayPause,
    required this.onClose,
    required this.speed,
    required this.onSpeed,
    required this.loudspeaker,
    required this.onLoudspeaker,
    this.subtitle,
    this.position = Duration.zero,
    this.duration,
    this.icon = Icons.graphic_eq_rounded,
    this.identifier,
    this.speedIdentifier,
    this.loudspeakerIdentifier,
    this.playPauseIdentifier,
    this.closeIdentifier,
    this.spokenTimes,
    this.loading = false,
  });

  /// Bar height, the progress line included.
  static const height = 60.0;

  /// How long a host takes to open the bar and to close it.
  static const openDuration = Duration(milliseconds: 220);

  /// The side of each control: four of them share the bar with the title on
  /// a narrow phone, so they keep the smallest touch target and no more.
  static const _control = 44.0;
  static const _controlConstraints = BoxConstraints.tightFor(width: _control, height: _control);

  final String title;
  final String? subtitle;

  /// Whether the clip plays now (the button offers pause) or is paused.
  final bool playing;
  final Duration position;

  /// How long the clip is; null while that is not known yet.
  final Duration? duration;

  /// What kind of clip it is, before the title.
  final IconData icon;
  final AudioMiniBarLabels labels;
  final VoidCallback onPlayPause;
  final VoidCallback onClose;

  /// The speed in use, as it is drawn ("1.5x").
  final String speed;

  /// Steps to the next speed.
  final VoidCallback onSpeed;

  /// Whether the clip is heard on the loudspeaker; the earpiece otherwise.
  final bool loudspeaker;

  /// Switches between the loudspeaker and the earpiece.
  final VoidCallback onLoudspeaker;

  /// Stable automation id of the bar.
  final String? identifier;

  /// Stable automation ids of the speed control, the loudspeaker switch, the
  /// play and pause button and the close.
  final String? speedIdentifier;
  final String? loudspeakerIdentifier;
  final String? playPauseIdentifier;
  final String? closeIdentifier;

  /// The elapsed and the total time as a screen reader says them; the drawn
  /// `0:12 / 0:30` would be read as times of day. Null keeps them silent.
  final String? spokenTimes;

  /// Whether the clip is still on its way: the bar stays up with the new
  /// title, its line runs without an end and play waits for the clip.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = duration;
    final progress = total == null || total == Duration.zero
        ? 0.0
        : (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final times = total == null ? formatClipTime(position) : '${formatClipTime(position)} / ${formatClipTime(total)}';

    return Semantics(
      container: true,
      label: labels.region,
      identifier: identifier,
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The times say how far it has got; the line would add a
            // percentage on its own, read as the value of the whole bar.
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: loading ? null : progress,
                minHeight: 2,
                backgroundColor: colors.outlineVariant,
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    // The title and the times are read as one.
                    child: MergeSemantics(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 12, end: 8),
                        child: Row(
                          spacing: 12,
                          children: [
                            Icon(icon, size: 20, color: colors.primary),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                  // The times never shrink: a long subtitle
                                  // gives way to them.
                                  DefaultTextStyle.merge(
                                    style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                                    maxLines: 1,
                                    child: Row(
                                      children: [
                                        if (subtitle case final subtitle?)
                                          Flexible(child: Text('$subtitle \u00B7 ', overflow: TextOverflow.ellipsis)),
                                        Semantics(
                                          label: spokenTimes,
                                          child: ExcludeSemantics(child: Text(times)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // The visible text is the value of the control: "Playback
                  // speed, 1.5x", not a name that is only a number.
                  SemanticAction.button(
                    label: labels.speed,
                    identifier: speedIdentifier,
                    child: Semantics(
                      value: speed,
                      child: TextButton(
                        onPressed: onSpeed,
                        style: TextButton.styleFrom(
                          minimumSize: const Size.square(_control),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: const StadiumBorder(),
                        ),
                        child: ExcludeSemantics(child: Text(speed)),
                      ),
                    ),
                  ),
                  SemanticAction(
                    identifier: loudspeakerIdentifier,
                    child: Semantics(
                      toggled: loudspeaker,
                      child: IconButton(
                        constraints: _controlConstraints,
                        padding: EdgeInsets.zero,
                        onPressed: onLoudspeaker,
                        isSelected: loudspeaker,
                        tooltip: labels.loudspeaker,
                        color: colors.primary,
                        icon: const Icon(Icons.volume_up_outlined),
                        selectedIcon: const Icon(Icons.volume_up_rounded),
                        style: IconButton.styleFrom(
                          backgroundColor: loudspeaker ? colors.primaryContainer : null,
                          foregroundColor: loudspeaker ? colors.onPrimaryContainer : null,
                        ),
                      ),
                    ),
                  ),
                  SemanticAction(
                    identifier: playPauseIdentifier,
                    child: IconButton(
                      constraints: _controlConstraints,
                      padding: EdgeInsets.zero,
                      onPressed: loading ? null : onPlayPause,
                      tooltip: playing ? labels.pause : labels.play,
                      color: colors.primary,
                      icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    ),
                  ),
                  SemanticAction(
                    identifier: closeIdentifier,
                    child: IconButton(
                      constraints: _controlConstraints,
                      padding: EdgeInsets.zero,
                      onPressed: onClose,
                      tooltip: labels.close,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
