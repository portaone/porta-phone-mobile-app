import 'package:material_ui/material_ui.dart';

import 'adaptive_metrics.dart';
import 'screen_shape.dart';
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
/// left above, and [bottom] - the choices - sit on the bottom of the face,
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
/// call, the list fading out above it. With [edgeAtEnd] it is placed as
/// Material 3 places it, in the room under the end of the list - the chats
/// and New chat: there under a short list or at the end of a long one; while
/// a long list is scrolled it shrinks and fades away, and the rows run to the
/// bottom of the face.
class WatchScrollList extends StatelessWidget {
  const WatchScrollList({
    super.key,
    required this.children,
    this.bottom,
    this.title,
    this.spacing = 0,
    this.opaque = false,
  }) : header = const [],
       itemCount = 0,
       itemBuilder = null,
       controller = null,
       edge = null,
       edgeAtEnd = false,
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
    this.edgeAtEnd = false,
    this.reverse = false,
  }) : children = const [],
       bottom = null,
       opaque = false;

  /// The rows, all built at once.
  final List<Widget> children;

  /// The choices pinned to the bottom of the face.
  final List<Widget>? bottom;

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

  /// Whether the [edge] button takes the room under the end of the list, as
  /// Material 3's edge button does - for a list of many rows with an action
  /// of its own (the chats and New chat) - rather than staying on the bottom
  /// of the face, over the rows, as the one action of a page about one thing
  /// does (a contact and Call).
  final bool edgeAtEnd;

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
          SliverPadding(
            padding: context.watchListPadding(),
            sliver: SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                children: [
                  Expanded(
                    child: Center(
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
    Widget build(ScrollController? controller) => reverse
        ? _reversed(controller, padding, lead, itemBuilder)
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
    if (edge != null && edgeAtEnd) {
      return _EdgeAtTheEnd(reserved: reserved, reverse: reverse, controller: controller, list: build, edge: edge);
    }
    final list = build(controller);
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
  Widget _reversed(
    ScrollController? controller,
    EdgeInsets padding,
    List<Widget> lead,
    IndexedWidgetBuilder itemBuilder,
  ) {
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

/// The edge button of a [WatchScrollList.builder] that takes the room under
/// the end of its list, as Material 3's edge button does: shown in full when
/// the end of the list is in view - always, under a list that does not fill
/// the face - and shrinking and fading away as the list is scrolled back
/// from its end, the list fading into the bottom of the face instead of
/// above it. Less than half shown, it is out of the way: taps go to the row
/// under it and a screen reader does not find it there, but reaches it at
/// the end of the list, where scrolling brings it back.
///
/// For a [reverse] list the end is the newest row, at the bottom at rest.
class _EdgeAtTheEnd extends StatefulWidget {
  const _EdgeAtTheEnd({
    required this.reserved,
    required this.reverse,
    required this.controller,
    required this.list,
    required this.edge,
  });

  /// The room the edge button takes at the bottom of the face.
  final double reserved;
  final bool reverse;

  /// The screen's controller of the list, if it has one.
  final ScrollController? controller;

  /// Builds the scrolling list on the controller it is given.
  final Widget Function(ScrollController controller) list;

  final Widget Function(BuildContext context, ButtonStyle overlay) edge;

  @override
  State<_EdgeAtTheEnd> createState() => _EdgeAtTheEndState();
}

class _EdgeAtTheEndState extends State<_EdgeAtTheEnd> {
  ScrollController? _own;

  ScrollController get _controller => widget.controller ?? (_own ??= ScrollController());

  /// Built once per build of the screen: following the scroll changes only
  /// the fade and the button, not the rows.
  late Widget _list = widget.list(_controller);

  /// How much of the button the fade leaves room for, from 0 to 1, as of the
  /// list's last scroll.
  double _shown = 0;

  @override
  void didUpdateWidget(_EdgeAtTheEnd oldWidget) {
    super.didUpdateWidget(oldWidget);
    _list = widget.list(_controller);
  }

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  double _shownAt(ScrollMetrics metrics) {
    // How far the end of the list is out of view.
    final away = widget.reverse ? metrics.extentBefore : metrics.extentAfter;
    return (1 - away / widget.reserved).clamp(0.0, 1.0);
  }

  bool _follow(ScrollMetrics metrics, int depth) {
    // The list's own scrolling only: not a text field's inside a row.
    if (depth == 0 && metrics.axis == Axis.vertical) {
      final shown = _shownAt(metrics);
      if (shown != _shown) setState(() => _shown = shown);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // Scrolled, or the list grew or shrank under a still end.
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) => _follow(notification.metrics, notification.depth),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) => _follow(notification.metrics, notification.depth),
        child: Stack(
          children: [
            WatchFadeMask(bottomInset: widget.reserved * _shown, fadeHeight: WatchScrollList._fadeHeight, child: _list),
            // Built as it is laid out, after the list: the list knows where its
            // end is by then, so the button is right in the list's first frame -
            // there under a short list, away over a long one.
            LayoutBuilder(
              builder: (context, _) {
                final position = _controller.hasClients ? _controller.position : null;
                final shown = position != null && position.hasContentDimensions && position.hasPixels
                    ? _shownAt(position)
                    : _shown;
                final away = shown < 0.5;
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: IgnorePointer(
                    ignoring: away,
                    child: ExcludeSemantics(
                      excluding: away,
                      child: Opacity(
                        opacity: shown,
                        child: Transform.scale(
                          scale: 0.8 + 0.2 * shown,
                          alignment: Alignment.bottomCenter,
                          child: WatchEdgeButton(builder: widget.edge),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
