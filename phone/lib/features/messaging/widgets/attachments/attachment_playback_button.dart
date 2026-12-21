// The messaging feature's own copy of the voicemail player's play button, kept
// here so that attachments do not reach into the voicemail feature. It is to be
// replaced by the app's shared playback service once that is merged.

import 'package:material_ui/material_ui.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

/// The round play / pause button of a sound of a conversation.
///
/// Shared by the idle row and the active player so both states expose the same
/// control to assistive technology: one node that says what the press will do
/// and carries the same identifier either way.
class AttachmentPlaybackButton extends StatelessWidget {
  const AttachmentPlaybackButton({super.key, required this.playing, required this.onPressed});

  /// Whether playback is running, which is what the button offers to stop.
  final bool playing;

  /// Null turns the button off: it is drawn as one that is, and says so.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;

    return SemanticAction.button(
      label: playing
          ? context.l10n.messaging_SemanticsLabel_attachmentPause
          : context.l10n.messaging_SemanticsLabel_attachmentPlay,
      identifier: messageAttachmentPlaybackId,
      child: Semantics(
        enabled: enabled,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // Off, the fill and the mark of a filled button that is off.
              color: enabled ? colorScheme.primary : colorScheme.onSurface.withValues(alpha: 0.12),
            ),
            child: Icon(
              playing ? Icons.pause : Icons.play_arrow,
              color: enabled ? colorScheme.onPrimary : colorScheme.onSurface.withValues(alpha: 0.38),
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}
