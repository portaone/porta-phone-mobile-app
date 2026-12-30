import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_duration.dart';
import 'package:webtrit_phone/features/messaging/utils/voice_recorder.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

import 'attachment_playback.dart';
import 'attachment_playback_controller.dart';
import 'attachment_playback_speed_button.dart';
import 'attachment_row.dart';
import 'waveform_bars.dart';

/// A voice message of a stored message: the control that plays it, its
/// waveform with the played part marked, and its time - how far it is while
/// it plays, how long it lasts otherwise.
class VoiceAttachmentView extends StatefulWidget {
  const VoiceAttachmentView({required this.attachment, super.key});

  final MessageAttachment attachment;

  @override
  State<VoiceAttachmentView> createState() => _VoiceAttachmentViewState();
}

class _VoiceAttachmentViewState extends State<VoiceAttachmentView> with AttachmentPlayback {
  /// What is drawn for a message that came without a waveform: an even line.
  static final _flatBars = List<double>.filled(VoiceRecorder.waveformSize, 0.15);

  @override
  MessageAttachment get attachment => widget.attachment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final controller = context.watch<AttachmentPlaybackController>();
    final bars = VoiceRecorder.barsOf(attachment.waveform) ?? _flatBars;
    final durationMs = attachment.durationMs;
    final listed = durationMs != null ? Duration(milliseconds: durationMs) : null;
    final failed = hasFailed(controller);

    // The length is said in words; drawn, "0:12" reads as a time of day.
    return Semantics(
      container: true,
      label: listed != null
          ? l10n.messaging_SemanticsLabel_attachmentVoice(spokenAttachmentDuration(l10n, listed))
          : l10n.messaging_Attachment_voice,
      identifier: messageAttachmentVoiceId,
      child: SizedBox(
        width: attachmentsWidthOf(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                AttachmentPlaybackControl(
                  loading: isLoading(controller),
                  playing: isPlaying(controller),
                  onPressed: onPlaybackPressed(controller),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ExcludeSemantics(
                    child: isActive(controller) && !failed
                        ? ValueListenableBuilder<Duration>(
                            valueListenable: controller.position,
                            builder: (context, position, _) =>
                                _Wave(bars: bars, position: position, length: controller.duration ?? listed),
                          )
                        : _Wave(bars: bars, position: null, length: listed),
                  ),
                ),
                if (isActive(controller) && !failed)
                  AttachmentPlaybackSpeedButton(speed: controller.speed, onPressed: controller.cycleSpeed),
              ],
            ),
            if (failed)
              Padding(
                padding: const EdgeInsets.only(left: kAttachmentMarkSide + 8),
                child: Text(
                  l10n.messaging_Attachment_playFailed,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The waveform and the time beside it: [position] of [length] while the
/// message plays, the [length] alone while it does not.
class _Wave extends StatelessWidget {
  const _Wave({required this.bars, required this.position, required this.length});

  final List<double> bars;
  final Duration? position;
  final Duration? length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final position = this.position;
    final length = this.length;
    final played = position != null && length != null && length > Duration.zero
        ? position.inMilliseconds / length.inMilliseconds
        : 0.0;
    final time = position ?? length;

    return Row(
      children: [
        Expanded(
          child: WaveformBars(bars: bars, played: played),
        ),
        if (time != null) ...[
          const SizedBox(width: 8),
          Text(
            drawnAttachmentDuration(time),
            // The figures of one width: the time does not shift as it runs.
            style: theme.textTheme.labelSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ],
    );
  }
}
