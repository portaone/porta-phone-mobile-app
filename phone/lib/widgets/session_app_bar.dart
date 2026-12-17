import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

/// What the bars of the session's screens share: [PageAppBar] on a screen
/// opened over a tab, [TabAppBar] on a tab's root.
///
/// It builds the [AppBar] and reports its size, so whatever every such bar
/// carries is added here once: the screen's [rows] under the title, laid out
/// alike on every screen, and under them the [SessionAppBarStrip] the session
/// holds, next to the content. A bar only says what is its own: the control before the title,
/// the title, the controls after it and the height of its title row. The
/// sign-in screens, the call screens and dialogs keep a plain [AppBar].
///
/// Takes the parts of [AppBar] those screens use; a screen that needs another
/// one adds it here.
abstract class SessionAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SessionAppBar({
    super.key,
    this.title,
    this.actions,
    this.rows = const [],
    this.flexibleSpace,
    this.backgroundColor,
    this.elevation,
  });

  final Widget? title;
  final List<Widget>? actions;

  /// The screen's own rows under the title - a tab strip, a search field, a
  /// filter - top to bottom. The bar gives each [rowHeight] with half of
  /// [rowGap] above and half below, so a row is only its controls.
  final List<Widget> rows;
  final Widget? flexibleSpace;
  final Color? backgroundColor;
  final double? elevation;

  /// The height of the title row; the theme's, or [kToolbarHeight], if null.
  double? get toolbarHeight;

  /// Whether the title is centred; the theme's choice, if null.
  bool? get centerTitle;

  /// The control before the title.
  Widget? buildLeading(BuildContext context);

  /// The width of the slot before the title; [AppBar]'s, if null.
  double? leadingWidthOf(BuildContext context) => null;

  /// The gap between the slot before the title and the title; [AppBar]'s,
  /// if null.
  double? titleSpacingOf(BuildContext context) => null;

  Widget? buildTitle(BuildContext context) => title;

  List<Widget>? buildActions(BuildContext context) => actions;

  /// Height of a row under the title, and of each control in it - a tab, the
  /// search field, the button that clears it.
  ///
  /// Every one of them is a tap target, so this is the floor: pass it to the
  /// control directly.
  static const rowHeight = kMinInteractiveDimension;

  /// The gap the bar keeps around each row, split above and below it: rows
  /// are this far apart, and the first is half of it off the title, whose
  /// avatar its controls would otherwise touch.
  static const rowGap = 6.0;

  /// The room every bar keeps under its rows for the session's strip.
  static const stripHeight = 60.0;

  /// Where content drawn into the title row of a bar without rows starts, on
  /// a screen whose body runs under its bar: under the status bar while the
  /// session's strip is closed, so it sits beside the back button, and under
  /// the whole bar once the strip is open, so the strip does not cover it; in
  /// between it moves with the strip.
  ///
  /// [toolbarHeight] is the height of the title row when the screen's own bar
  /// theme sets one that [context], above the screen's scaffold, does not see.
  static double titleRowContentTop(BuildContext context, {double? toolbarHeight}) {
    final extent = context.select<SessionAppBarStrip?, double>((strip) => strip?.extent ?? 0);
    final titleRow = toolbarHeight ?? AppBarTheme.of(context).toolbarHeight ?? kToolbarHeight;
    return MediaQuery.paddingOf(context).top + extent * (titleRow + stripHeight);
  }

  /// The size [AppBar] itself reports, with the whole strip. Scaffold reads a
  /// height the theme sets for the title row only from that size, so a
  /// computed one would drop it.
  ///
  /// Scaffold takes it as the most the bar may grow to: it starts the body
  /// where the bar it lays out ends. So the bar takes only the part of the
  /// strip that is open (see [build]), and the screen under it follows the
  /// strip without building again.
  @override
  Size get preferredSize => AppBar(
    toolbarHeight: toolbarHeight,
    bottom: _Bottom(rows: rows, stripExtent: 1),
  ).preferredSize;

  @override
  Widget build(BuildContext context) {
    final extent = context.select<SessionAppBarStrip?, double>((strip) => strip?.extent ?? 0);
    final strip = context.select<SessionAppBarStrip?, Widget?>((strip) => strip?.child);
    final stripExtent = strip == null ? 0.0 : extent;
    final bar = AppBar(
      title: buildTitle(context),
      leading: buildLeading(context),
      leadingWidth: leadingWidthOf(context),
      titleSpacing: titleSpacingOf(context),
      actions: buildActions(context),
      // Under a strip the bar keeps its bottom while the strip is closed too:
      // AppBar lays the title row out differently with and without one, and
      // switching would build the title and the actions again each time the
      // strip opens or closes, taking a screen reader's focus off them.
      bottom: rows.isEmpty && strip == null ? null : _Bottom(rows: rows, stripExtent: stripExtent, strip: strip),
      flexibleSpace: flexibleSpace,
      backgroundColor: backgroundColor,
      elevation: elevation,
      centerTitle: centerTitle,
      toolbarHeight: toolbarHeight,
    );
    return SizedBox(
      height: MediaQuery.paddingOf(context).top + AppBar.preferredHeightFor(context, bar.preferredSize),
      child: bar,
    );
  }
}

/// What the session lays under the bar of each of its screens: its [child]
/// opened [extent] of the way, 0 hidden, 1 all [SessionAppBar.stripHeight]
/// of it. One for the session, provided above its screens, so every bar opens
/// it alike; with none above, the bars carry nothing there.
class SessionAppBarStrip extends ChangeNotifier {
  SessionAppBarStrip({required this.child});

  final Widget child;

  double _extent = 0;

  double get extent => _extent;

  set extent(double value) {
    if (value == _extent) return;
    _extent = value;
    notifyListeners();
  }
}

/// The [rows] under the title, then the [strip] opened [stripExtent] of the
/// way.
class _Bottom extends StatelessWidget implements PreferredSizeWidget {
  const _Bottom({required this.rows, required this.stripExtent, this.strip});

  final List<Widget> rows;
  final double stripExtent;
  final Widget? strip;

  @override
  Size get preferredSize => Size.fromHeight(
    rows.length * (SessionAppBar.rowHeight + SessionAppBar.rowGap) + SessionAppBar.stripHeight * stripExtent,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: SessionAppBar.rowGap / 2),
            // Loose inside the row, so a control keeps a width of its own,
            // and at its top, so one shorter than the row starts where the
            // row does.
            child: SizedBox(
              height: SessionAppBar.rowHeight,
              child: Align(alignment: Alignment.topCenter, child: row),
            ),
          ),
        if (stripExtent > 0)
          ClipRect(
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: stripExtent,
              child: Opacity(
                opacity: stripExtent,
                child: SizedBox(height: SessionAppBar.stripHeight, child: strip),
              ),
            ),
          ),
      ],
    );
  }
}
