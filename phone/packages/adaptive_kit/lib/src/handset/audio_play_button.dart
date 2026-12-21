import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/semantic_action.dart';

/// What the play button of a clip offers, and so which glyph it shows.
enum AudioPlayButtonAction {
  /// Start or resume: a play glyph.
  play,

  /// Pause what plays: a pause glyph.
  pause,

  /// Play a clip that has played to its end again: a replay glyph.
  replay,

  /// Try a clip that could not be loaded again: a retry glyph on the error
  /// colour.
  retry,
}

/// The round play button of an audio clip, the same size in every place a
/// clip is shown, so a list of clips lines up on one column.
///
/// [side] is the drawn circle; the button takes at least
/// [kMinInteractiveDimension] square, so a tap just outside the circle still
/// presses it. While the clip is on its way a ring turns around the button,
/// outside it, so nothing next to the button moves when loading starts or
/// ends.
///
/// Colours are the theme's pair: [ColorScheme.primary] under
/// [ColorScheme.onPrimary], or the error pair for [AudioPlayButtonAction.retry],
/// so the contrast of the glyph is the contrast the brand's scheme gives.
class AudioPlayButton extends StatelessWidget {
  const AudioPlayButton({
    super.key,
    required this.action,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.side = defaultSide,
    this.identifier,
  });

  /// The side of the circle in the phone layouts.
  static const defaultSide = 44.0;

  /// The side of the square the button takes, the circle [side] in its
  /// middle.
  static double touchSideOf(double side) => math.max(side, kMinInteractiveDimension);

  static const _ringGap = 4.0;
  static const _ringWidth = 3.0;

  final AudioPlayButtonAction action;

  /// What a screen reader says for the button: what the press does.
  final String label;

  /// Null shows the button disabled: the clip cannot be played now.
  final VoidCallback? onPressed;

  /// Whether the clip is on its way: the ring turns around the button.
  final bool loading;

  final double side;

  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final retry = action == AudioPlayButtonAction.retry;
    final background = !enabled
        ? colorScheme.onSurface.withValues(alpha: 0.12)
        : retry
        ? colorScheme.error
        : colorScheme.primary;
    final foreground = !enabled
        ? colorScheme.onSurface.withValues(alpha: 0.38)
        : retry
        ? colorScheme.onError
        : colorScheme.onPrimary;

    final touchSide = touchSideOf(side);
    // The ring stands [_ringGap] off the circle, whatever room the touch
    // square leaves around it.
    final ringInset = (touchSide - side) / 2 - _ringGap;

    return SemanticAction.button(
      label: label,
      identifier: identifier,
      // Loading keeps the button and the focus on it, so the button itself
      // announces the change of its name, as a live region.
      child: Semantics(
        liveRegion: loading,
        // The ring between the circle and the touch square answers the tap
        // too; the circle's own ink answers inside it.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onPressed,
          child: SizedBox.square(
            dimension: touchSide,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (loading)
                  Positioned(
                    left: ringInset,
                    top: ringInset,
                    right: ringInset,
                    bottom: ringInset,
                    child: ExcludeSemantics(
                      child: CircularProgressIndicator(
                        strokeWidth: _ringWidth,
                        color: colorScheme.primary,
                        backgroundColor: colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ),
                Material(
                  color: background,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onPressed,
                    child: SizedBox.square(
                      dimension: side,
                      child: Icon(_iconOf(action), color: foreground, size: side * 0.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static IconData _iconOf(AudioPlayButtonAction action) => switch (action) {
    AudioPlayButtonAction.play => Icons.play_arrow_rounded,
    AudioPlayButtonAction.pause => Icons.pause_rounded,
    AudioPlayButtonAction.replay => Icons.replay_rounded,
    AudioPlayButtonAction.retry => Icons.refresh_rounded,
  };
}
