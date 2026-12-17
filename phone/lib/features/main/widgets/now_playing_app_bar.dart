// The mini player under the toolbars of the session's screens.
//
// Role: puts the [NowPlayingBar] into the session's [SessionAppBarStrip], the
// strip every [SessionAppBar] lays under its title and the screen's own rows
// (search, filters), next to the content, and opens and closes it by degrees.
//
// Callers: [MainShell] holds one [NowPlayingStripHost] around its router.
//
// Steps: the host follows the session's [AudioPlaybackService] and eases the
// strip's [SessionAppBarStrip.extent] from 0 to 1 when the bar is up
// ([NowPlayingBar.shows]) and back; every [SessionAppBar] depends on that
// extent and takes that much of the strip's height on every step.
//
// Elsewhere: what the bar shows and does is [NowPlayingBar]; how a bar makes
// room for the strip is [SessionAppBar]; how a list keeps its rows in place
// while it opens is [StripScrollAnchor].

import 'package:material_ui/material_ui.dart';

import 'package:adaptive_kit/adaptive_kit.dart';
import 'package:provider/provider.dart';

import 'package:webtrit_phone/services/services.dart';
import 'package:webtrit_phone/widgets/session_app_bar.dart';

import 'now_playing_bar.dart';

/// Holds the session's [SessionAppBarStrip] with the [NowPlayingBar] in it,
/// for the screens under [child], and eases its extent after the session's
/// player.
class NowPlayingStripHost extends StatefulWidget {
  const NowPlayingStripHost({super.key, required this.child});

  final Widget child;

  @override
  State<NowPlayingStripHost> createState() => _NowPlayingStripHostState();
}

class _NowPlayingStripHostState extends State<NowPlayingStripHost> with SingleTickerProviderStateMixin {
  final _strip = SessionAppBarStrip(child: const NowPlayingBar());
  late final AnimationController _controller = AnimationController(vsync: this, duration: AudioMiniBar.openDuration)
    ..addListener(() => _strip.extent = Curves.easeOutCubic.transform(_controller.value));
  late final AudioPlaybackService _service = context.read<AudioPlaybackService>()..addListener(_follow);
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _follow();
  }

  void _follow() {
    final up = NowPlayingBar.shows(_service);
    final target = up ? 1.0 : 0.0;
    if (_controller.value == target) return;
    if (_still) {
      _controller.value = target;
    } else if (up) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _service.removeListener(_follow);
    _controller.dispose();
    _strip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider<SessionAppBarStrip?>.value(value: _strip, child: widget.child);
}
