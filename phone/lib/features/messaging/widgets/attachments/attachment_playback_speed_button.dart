import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';

import 'package:adaptive_kit/adaptive_kit.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

/// The speed of the sound of a conversation that the player holds, in its row:
/// a press steps to the next one. Its strings are those of the speed control of
/// the app's other audio player, which says the same.
class AttachmentPlaybackSpeedButton extends StatelessWidget {
  const AttachmentPlaybackSpeedButton({super.key, required this.speed, required this.onPressed});

  /// The speed in use: 1 is as recorded.
  final double speed;

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final drawn = l10n.audioClip_Label_speed(
      NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(speed),
    );

    // The visible text is the value of the control: "Playback speed, 1.5x",
    // not a name that is only a number.
    return SemanticAction.button(
      label: l10n.audioClip_SemanticsLabel_speed,
      identifier: messageAttachmentSpeedId,
      child: Semantics(
        value: drawn,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            minimumSize: const Size.square(40),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const StadiumBorder(),
          ),
          child: ExcludeSemantics(child: Text(drawn)),
        ),
      ),
    );
  }
}
