// The sign that a participant's video comes in a format this phone cannot decode: a small
// camera-off badge on his picture. The same badge on his row of the conference panel
// (conference_panel.dart) and on his tile (conference_full_screen.dart); the tile also says it
// in words under the picture.
import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// [child], a participant's picture, with a camera-off badge at its lower right corner, inside
/// its bounds so that a row or a tile keeps its size. The badge scales with the picture where a
/// tile scales it.
class VideoNotSupportedBadge extends StatelessWidget {
  const VideoNotSupportedBadge({super.key, this.identifier, required this.child});

  /// The badge's size on a row's picture of 36 dp ([CallRowAvatar.radius]); a tile scales both.
  static const double _diameter = 16;

  /// The badge's node, read as "Video not supported", for a row; `null` on a tile, which has a
  /// node of its own that says so and draws the badge only.
  final String? identifier;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final identifier = this.identifier;
    final Widget badge = Container(
      width: _diameter,
      height: _diameter,
      decoration: BoxDecoration(color: colors.inverseSurface, shape: BoxShape.circle),
      child: Icon(Icons.videocam_off, size: 10, color: colors.onInverseSurface),
    );
    return Stack(
      children: [
        child,
        Positioned(
          right: 0,
          bottom: 0,
          child: identifier == null
              ? ExcludeSemantics(child: badge)
              : SemanticId(
                  identifier: identifier,
                  child: Semantics(label: context.l10n.call_ConferenceFullScreen_videoNotSupported, child: badge),
                ),
        ),
      ],
    );
  }
}
