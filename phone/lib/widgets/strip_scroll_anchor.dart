// Keeps a list's rows where they are while the session's strip opens.
//
// Role: the strip under the toolbar of the session's screens (the mini
// player) takes its height from the top of the screen's body, so without this
// every row of a list under it would move down as it opens - under the finger
// that has just pressed Play in one of them - and back up as it closes.
//
// Callers: the lists a clip is started from - the voicemail list, the Recents
// list - around their scroll view, with its controller, which must be a
// [StripAnchoredScrollController].
//
// Steps: it follows the [SessionAppBarStrip] above it and, on every step of
// its extent, scrolls the list by as much as the strip took or gave back,
// before the frame is laid out, so the rows stay in place on screen. A drag or
// a fling in progress goes on: the list's [StripAnchoredScrollController]
// shifts its position without ending it.
//
// Elsewhere: how far the strip is open is [NowPlayingStripHost]; how a bar
// makes room for it is [SessionAppBar].

import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

import 'session_app_bar.dart';

/// Keeps the rows of the list [controller] scrolls in place on screen while
/// the session's strip opens or closes over it.
///
/// A list too short to scroll moves with the strip: there is nothing to take
/// up the difference.
class StripScrollAnchor extends StatefulWidget {
  const StripScrollAnchor({super.key, required this.controller, required this.child});

  /// The controller of the list in [child].
  final StripAnchoredScrollController controller;

  final Widget child;

  @override
  State<StripScrollAnchor> createState() => _StripScrollAnchorState();
}

class _StripScrollAnchorState extends State<StripScrollAnchor> {
  SessionAppBarStrip? _strip;
  double _extent = 0;

  @override
  void initState() {
    super.initState();
    // One strip for the whole session, above every screen.
    _strip = Provider.of<SessionAppBarStrip?>(context, listen: false)?..addListener(_follow);
    _extent = _strip?.extent ?? 0;
  }

  @override
  void dispose() {
    _strip?.removeListener(_follow);
    super.dispose();
  }

  void _follow() {
    final extent = _strip?.extent ?? 0;
    final taken = (extent - _extent) * SessionAppBar.stripHeight;
    _extent = extent;
    if (taken == 0 || !widget.controller.hasClients) return;
    (widget.controller.position as _AnchoredScrollPosition).shiftBy(taken);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The controller of a list under a [StripScrollAnchor]: its position can be
/// shifted without stopping the person's scroll.
class StripAnchoredScrollController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _AnchoredScrollPosition(
        physics: physics,
        context: context,
        initialPixels: initialScrollOffset,
        keepScrollOffset: keepScrollOffset,
        oldPosition: oldPosition,
        debugLabel: debugLabel,
      );
}

class _AnchoredScrollPosition extends ScrollPositionWithSingleContext {
  _AnchoredScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// Scrolls by [delta], what the strip took from the viewport, so the rows
  /// stay where they are on screen - a strip that opens or closes while the
  /// list moves under the finger or flies on after it must not stop it.
  void shiftBy(double delta) {
    if (!hasContentDimensions || maxScrollExtent <= minScrollExtent) return;
    // The viewport loses what the strip takes, so the furthest the list can
    // go grows by as much.
    final furthest = maxScrollExtent + delta;
    // A list pulled past its edge (iOS) stays past it by as much: clamped, it
    // would jump back under the finger.
    final target = outOfRange
        ? pixels + delta
        : (pixels + delta).clamp(minScrollExtent, furthest < minScrollExtent ? minScrollExtent : furthest);

    final current = activity;
    if (current is DragScrollActivity) {
      // A drag moves the list by the finger's steps, from wherever it is.
      correctPixels(target);
      notifyListeners();
      return;
    }
    // A fling flies along a path of its own, which a correction alone would
    // put back: it starts again from here, as fast as it was going.
    final velocity = current is BallisticScrollActivity ? current.velocity : 0.0;
    jumpTo(target);
    if (velocity != 0) goBallistic(velocity);
  }
}
