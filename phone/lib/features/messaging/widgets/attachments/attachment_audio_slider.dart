// The messaging feature's own copy of the voicemail player's slider, kept here
// so that attachments do not reach into the voicemail feature. It is to be
// replaced by the app's shared playback service once that is merged.

import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_duration.dart';

/// The track of a sound of a conversation that plays: where it stands, dragged
/// to move through it.
class AttachmentAudioSlider extends StatelessWidget {
  const AttachmentAudioSlider({super.key, required this.position, required this.duration, required this.onSeek});

  final Duration position;

  /// How long the recording is; null while nobody knows - its source did not
  /// say and the recording has not been loaded. No time is drawn then: a
  /// `0:00` would be a length the message does not have.
  final Duration? duration;

  final ValueChanged<Duration> onSeek;

  /// The radius of the thumb the theme's slider draws.
  static const _thumbRadius = 10.0;

  void _handleChanged(double value) {
    onSeek(Duration(milliseconds: value.toInt()));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final duration = this.duration;
    final clampedPosition = duration != null && position > duration ? duration : position;
    final timeStyle = textTheme.labelSmall?.copyWith(
      color: colorScheme.onSurface.withValues(alpha: 0.5),
      // Digits of one width, so the track does not move as the seconds run.
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final slider = Slider(
      padding: EdgeInsets.zero,
      value: duration == null ? 0 : clampedPosition.inMilliseconds.toDouble(),
      max: (duration?.inMilliseconds.toDouble() ?? 0).clamp(1, double.infinity),
      onChanged: _handleChanged,
      activeColor: colorScheme.primary,
      inactiveColor: colorScheme.onSurface.withValues(alpha: 0.1),
      // Without it a screen reader says where the thumb is as a percentage,
      // which tells nobody how far into the message they are.
      semanticFormatterCallback: duration == null
          ? null
          : (value) => l10n.messaging_SemanticsValue_attachmentPlaybackPosition(
              spokenAttachmentDuration(l10n, Duration(milliseconds: value.toInt())),
              spokenAttachmentDuration(l10n, duration),
            ),
    );
    if (duration == null) return slider;

    // The times stand beside the track, inside the height of the row. Drawn
    // under it they would hang out of the row, over whatever the message
    // shows next, its time first. They are for the eye only: read out, `0:10`
    // is a time of day; the slider and the message's row say the same in words.
    return Row(
      children: [
        ExcludeSemantics(child: Text(drawnAttachmentDuration(clampedPosition), style: timeStyle)),
        // The track has no padding of its own, so at either end the thumb
        // hangs over it by its radius: the gap is that radius and a space.
        const SizedBox(width: _thumbRadius + 8),
        Expanded(child: slider),
        const SizedBox(width: _thumbRadius + 8),
        ExcludeSemantics(child: Text(drawnAttachmentDuration(duration), style: timeStyle)),
      ],
    );
  }
}
