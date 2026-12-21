import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/adaptive_metrics.dart';
import '../core/screen_shape.dart';
import 'watch_edge_button.dart';
import 'watch_fade_mask.dart';
import 'watch_title.dart';

/// A watch screen that is a list - no main action at the bottom unless a
/// [WatchScrollList.builder] is given an [edge]: the [children] scroll with
/// the padding a face needs and fade into its bottom edge, the last of them
/// able to scroll clear of the fade.
///
/// The counterpart of `WatchActionLayout`, for a menu or a list of choices.
///
/// With [bottom], the list is split: [children] are centred in the room
/// left above - or placed there by [childrenAlignment], a small header kept
/// on top - and [bottom] - the choices - sit on the bottom of the face,
/// where a thumb reaches and where the edge button sits on other screens.
/// When the two do not fit together, the whole scrolls as one column.
///
/// As a page of its own - a list opened over another screen - it takes an
/// optional [title], a [spacing] between the [children], and [opaque] paints
/// the page's background.
///
/// [WatchScrollList.builder] is the same list for rows there can be many of -
/// a call history, contacts: the rows are built as they scroll into view,
/// after the title and an optional [header] (a filter), and a [controller]
/// lets the screen load more as the end comes near. With an [edge], the
/// page's one action is the edge button: the calls with a number and the
/// call, the list fading out above it. With [edgeScrollsAway] it gets out of
/// the way of the rows being read - the chats and New chat: there at the
/// start of the list and at its end (always, under a short list); while a
/// long list is scrolled through it shrinks and fades away, and the rows run
/// to the bottom of the face.
class WatchScrollList extends StatelessWidget {
  const WatchScrollList({
    super.key,
    required this.children,
    this.bottom,
    this.childrenAlignment = Alignment.center,
    this.title,
    this.spacing = 0,
    this.opaque = false,
  }) : header = const [],
       itemCount = 0,
       itemBuilder = null,
       controller = null,
       edge = null,
       edgeScrollsAway = false,
       reverse = false;

  const WatchScrollList.builder({
    super.key,
    required this.itemCount,
    required IndexedWidgetBuilder this.itemBuilder,
    this.title,
    this.header = const [],
    this.spacing = 0,
    this.controller,
    this.edge,
    this.edgeScrollsAway = false,
    this.reverse = false,
  }) : children = const [],
       bottom = null,
       childrenAlignment = Alignment.center,
       opaque = false;

  /// The rows, all built at once.
  final List<Widget> children;

  /// The choices pinned to the bottom of the face.
  final List<Widget>? bottom;

  /// Where [children] sit in the room left above [bottom].
  final AlignmentGeometry childrenAlignment;

  /// The list's title, on top of it, scrolling away with it.
  final String? title;

  /// The room between two rows.
  final double spacing;

  /// Whether the list paints the page's background.
  final bool opaque;

  /// What sits between the title and the rows of a [WatchScrollList.builder].
  final List<Widget> header;

  /// How many rows [itemBuilder] builds.
  final int itemCount;

  /// Builds the row at an index when it scrolls into view.
  final IndexedWidgetBuilder? itemBuilder;

  /// The list's scroll controller, to follow how far it is scrolled.
  final ScrollController? controller;

  /// Builds the edge button of a [WatchScrollList.builder] over [overlay], the
  /// edge button's size and shape, to merge over the screen's own style.
  final Widget Function(BuildContext context, ButtonStyle overlay)? edge;

  /// Whether the [edge] button goes away while the list is scrolled through
  /// and is there at its start and its end - for a list of many rows with an
  /// action of its own (the chats and New chat), reached on opening the list
  /// without scrolling it to its end - rather than staying on the bottom of
  /// the face, over the rows, as the one action of a page about one thing
  /// does (a contact and Call).
  final bool edgeScrollsAway;

  /// Row 0 at the bottom, the list opening there and scrolling up to the
  /// older rows and the title - a conversation, newest message last.
  final bool reverse;

  static const _fadeHeight = 26.0;

  @override
  Widget build(BuildContext context) {
    final list = _list(context);
    if (!opaque) return list;
    return Material(color: Theme.of(context).scaffoldBackgroundColor, child: list);
  }

  List<Widget> _spaced(BuildContext context) {
    final title = this.title;
    return [
      if (title != null) ...[WatchTitle(title), SizedBox(height: context.adaptiveMetrics.gap)],
      for (final (index, child) in children.indexed) ...[
        if (index > 0 && spacing > 0) SizedBox(height: spacing),
        child,
      ],
    ];
  }

  Widget _list(BuildContext context) {
    final itemBuilder = this.itemBuilder;
    if (itemBuilder != null) return _lazy(context, itemBuilder);
    final children = _spaced(context);
    final bottom = this.bottom;
    if (bottom != null) {
      // Pinned to the bottom there is nothing to fade into, and a fade
      // would dim the last choice at rest.
      return CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            // The padding inside what fills the face, not around it: the
            // choices then rest clear of the bottom edge, where a round face
            // narrows, and a column that fits has nothing to scroll.
            child: Padding(
              padding: context.watchListPadding(),
              child: Column(
                children: [
                  Expanded(
                    child: Align(
                      alignment: childrenAlignment,
                      child: Column(mainAxisSize: MainAxisSize.min, children: children),
                    ),
                  ),
                  ...bottom,
                ],
              ),
            ),
          ),
        ],
      );
    }
    return WatchFadeMask(
      fadeHeight: _fadeHeight,
      child: ListView(
        padding: context.watchListPadding(minBottom: _fadeHeight + context.adaptiveMetrics.gap),
        children: children,
      ),
    );
  }

  Widget _lazy(BuildContext context, IndexedWidgetBuilder itemBuilder) {
    final title = this.title;
    final gap = context.adaptiveMetrics.gap;
    final lead = [
      if (title != null) ...[WatchTitle(title), SizedBox(height: gap)],
      for (final widget in header) ...[widget, SizedBox(height: gap)],
    ];
    final edge = this.edge;
    final reserved = edge == null ? 0.0 : WatchEdgeButton.reservedHeight(context);
    final padding = context.watchListPadding(minBottom: reserved + _fadeHeight + gap);
    final list = reverse
        ? _reversed(padding, lead, itemBuilder)
        : ListView.builder(
            controller: controller,
            padding: padding,
            itemCount: lead.length + itemCount,
            itemBuilder: (context, index) {
              if (index < lead.length) return lead[index];
              final row = index - lead.length;
              final child = itemBuilder(context, row);
              if (row == 0 || spacing == 0) return child;
              return Padding(
                padding: EdgeInsets.only(top: spacing),
                child: child,
              );
            },
          );
    if (edge != null && edgeScrollsAway) return _EdgeScrollingAway(reserved: reserved, list: list, edge: edge);
    if (edge == null) return WatchFadeMask(fadeHeight: _fadeHeight, child: list);
    return Stack(
      children: [
        WatchFadeMask(bottomInset: reserved, fadeHeight: _fadeHeight, child: list),
        Align(
          alignment: Alignment.bottomCenter,
          child: WatchEdgeButton(builder: edge),
        ),
      ],
    );
  }

  /// Row 0 at the bottom, the rows going up from it; the title and header
  /// above the oldest row, held to the top of the face while the rows are
  /// too few to fill it - a short conversation keeps its name at the top.
  Widget _reversed(EdgeInsets padding, List<Widget> lead, IndexedWidgetBuilder itemBuilder) {
    return CustomScrollView(
      controller: controller,
      reverse: true,
      slivers: [
        SliverPadding(
          padding: padding.copyWith(top: 0),
          sliver: SliverList.builder(
            itemCount: itemCount,
            itemBuilder: (context, index) {
              final child = itemBuilder(context, index);
              if (index == 0 || spacing == 0) return child;
              return Padding(
                padding: EdgeInsets.only(bottom: spacing),
                child: child,
              );
            },
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(padding.left, padding.top, padding.right, 0),
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: Column(mainAxisSize: MainAxisSize.min, children: lead),
            ),
          ),
        ),
      ],
    );
  }
}

/// The edge button of a [WatchScrollList.builder] that gets out of the way
/// of the rows being read: there at the start of the list and at its end -
/// always, under a list that does not fill the face - and gone while the
/// list is scrolled through, the list fading into the bottom of the face
/// instead of above it. It fades and shrinks away, and back, as the near
/// end leaves the view or comes into it. Away, taps go to the row under it
/// and a screen reader does not find it over the rows; it reaches it at
/// either end of the list, where scrolling brings it back.
class _EdgeScrollingAway extends StatefulWidget {
  const _EdgeScrollingAway({required this.reserved, required this.list, required this.edge});

  /// The room the edge button takes at the bottom of the face.
  final double reserved;

  /// The scrolling list.
  final Widget list;

  final Widget Function(BuildContext context, ButtonStyle overlay) edge;

  @override
  State<_EdgeScrollingAway> createState() => _EdgeScrollingAwayState();
}

class _EdgeScrollingAwayState extends State<_EdgeScrollingAway> {
  static const _duration = Duration(milliseconds: 200);

  /// Whether an end of the list is in view. A list opens at an end, so the
  /// button is there in its first frame.
  bool _shown = true;

  bool _follow(ScrollMetrics metrics, int depth) {
    // The list's own scrolling only: not a text field's inside a row.
    if (depth == 0 && metrics.axis == Axis.vertical) {
      // Within half the button's room of the start or the end.
      final shown = math.min(metrics.extentBefore, metrics.extentAfter) <= widget.reserved / 2;
      if (shown != _shown) setState(() => _shown = shown);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : _duration;
    // Scrolled, or the list grew or shrank under a still end.
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) => _follow(notification.metrics, notification.depth),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) => _follow(notification.metrics, notification.depth),
        child: Stack(
          children: [
            // The fade follows the button down and up, in the same time.
            TweenAnimationBuilder<double>(
              tween: Tween(end: shown ? widget.reserved : 0),
              duration: duration,
              builder: (context, inset, list) =>
                  WatchFadeMask(bottomInset: inset, fadeHeight: WatchScrollList._fadeHeight, child: list!),
              child: widget.list,
            ),
            Align(
              alignment: Alignment.bottomCenter,
              // Away, nothing reaches it: not a touch, not a screen reader,
              // not the focus a keyboard or a crown moves.
              child: IgnorePointer(
                ignoring: !shown,
                child: ExcludeFocus(
                  excluding: !shown,
                  child: ExcludeSemantics(
                    excluding: !shown,
                    child: AnimatedOpacity(
                      opacity: shown ? 1 : 0,
                      duration: duration,
                      child: AnimatedScale(
                        scale: shown ? 1 : 0.8,
                        alignment: Alignment.bottomCenter,
                        duration: duration,
                        child: WatchEdgeButton(builder: widget.edge),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
