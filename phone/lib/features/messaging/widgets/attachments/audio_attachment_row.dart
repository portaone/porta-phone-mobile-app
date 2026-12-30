import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_duration.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/utils.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'attachment_audio_slider.dart';
import 'attachment_kind_view.dart';
import 'attachment_playback.dart';
import 'attachment_playback_controller.dart';
import 'attachment_playback_speed_button.dart';
import 'attachment_row.dart';

/// An audio file of a stored message - a song, a recording picked as a file,
/// the sound of a message of a mobile operator: its name, the control that
/// plays it, and while it plays a slider to move through it; its size and
/// length otherwise.
class AudioAttachmentRow extends StatefulWidget {
  const AudioAttachmentRow({required this.attachment, super.key});

  final MessageAttachment attachment;

  @override
  State<AudioAttachmentRow> createState() => _AudioAttachmentRowState();
}

class _AudioAttachmentRowState extends State<AudioAttachmentRow> with AttachmentPlayback {
  @override
  MessageAttachment get attachment => widget.attachment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final controller = context.watch<AttachmentPlaybackController>();
    final size = attachment.size;
    final durationMs = attachment.durationMs;
    final listed = durationMs != null ? Duration(milliseconds: durationMs) : null;
    final failed = hasFailed(controller);

    final facts = [
      if (listed != null) drawnAttachmentDuration(listed),
      if (size != null) formatBytes(size, l10n),
    ].join(' · ');

    return SemanticId(
      identifier: messageAttachmentAudioId,
      child: SizedBox(
        width: attachmentsWidthOf(context),
        child: Row(
          children: [
            AttachmentPlaybackControl(
              loading: isLoading(controller),
              playing: isPlaying(controller),
              onPressed: onPlaybackPressed(controller),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    attachment.fileName ?? attachment.kind.label(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (failed)
                    Text(
                      l10n.messaging_Attachment_playFailed,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                    )
                  else if (isActive(controller))
                    ValueListenableBuilder<Duration>(
                      valueListenable: controller.position,
                      builder: (context, position, _) => AttachmentAudioSlider(
                        position: position,
                        duration: controller.duration ?? listed,
                        onSeek: controller.seek,
                      ),
                    )
                  else if (facts.isNotEmpty)
                    // The length is drawn for the eye; read out, "3:05" is a time of day.
                    ExcludeSemantics(
                      excluding: listed != null && size == null,
                      child: Text(facts, maxLines: 1, style: theme.textTheme.bodySmall),
                    ),
                ],
              ),
            ),
            if (isActive(controller) && !failed)
              AttachmentPlaybackSpeedButton(speed: controller.speed, onPressed: controller.cycleSpeed),
          ],
        ),
      ),
    );
  }
}
