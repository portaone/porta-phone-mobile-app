import 'package:material_ui/material_ui.dart';

import 'adaptive_metrics.dart';
import 'screen_shape.dart';
import 'watch_action_layout.dart';
import 'watch_edge_layout.dart';
import 'watch_fade_mask.dart';
import 'watch_spinner.dart';
import 'watch_title.dart';

/// A watch screen with nothing to list yet: a section empty, on its way, failed
/// or refused. Every list section shows these states the same way, in place of
/// the phone's placeholders with a paragraph and inline buttons.
///
/// The section's [title] stays at the top. The state takes the middle: an
/// optional [icon], the [message] in one or two lines and an optional [hint]
/// under it, read as one node by assistive technology. When there is something
/// to do about it - try again, open the settings, start a chat - it is the
/// [action], the edge button along the bottom of the face.
///
/// [WatchStatePage.loading] is the section on its way: a spinner in the middle,
/// an optional [hint] under it ("Connecting..."), no action.
///
/// A section whose list has a [header] - the chip that picks which list it
/// shows - keeps it where the list has it: right under the title, at the
/// list's top padding, with the state in the room under it, without the icon.
/// The chip is the control people tap again and again, so it does not move
/// when the list it shows turns out empty.
///
/// The state is a live region: when a section's loading page is replaced by
/// what came of it, a screen reader says the new state without the person
/// moving to it. The middle scrolls when it does not fit and fades into the
/// edge below it, as the kit's lists do.
class WatchStatePage extends StatelessWidget {
  const WatchStatePage({
    super.key,
    required String this.message,
    this.title,
    this.header = const [],
    this.footer = const [],
    this.icon,
    this.hint,
    this.action,
  }) : progressLabel = null;

  const WatchStatePage.loading({
    super.key,
    required String this.progressLabel,
    this.title,
    this.header = const [],
    this.footer = const [],
    this.hint,
  }) : icon = null,
       message = null,
       action = null;

  /// The section's name, at the top of the face.
  final String? title;

  /// What the section's list has between its title and its rows - the chip
  /// that shows another of its lists - laid out as the list lays it out, so
  /// it stays in place while the list empties, loads or fails.
  final List<Widget> header;

  /// What the page offers beside its state - Log out on a page that cannot
  /// reach its server - so the state is not a dead end: under the state in
  /// the middle, scrolling with it, so the state itself is what a small face
  /// shows first. The chip of a list section goes in the [header] instead,
  /// where the list has it.
  final List<Widget> footer;

  /// Drawn at the icon size of the state (smaller on a small face) in the
  /// face's muted colour, unless it sets its own; decoration only, never read
  /// out. Not drawn under a [header].
  final Widget? icon;

  /// What the state is, in one or two lines; null only on [WatchStatePage.loading].
  final String? message;

  /// A line under the message: what it means or what to do.
  final String? hint;

  /// What can be done about the state, on the edge button.
  final WatchAction? action;

  /// What a screen reader says for the spinner of [WatchStatePage.loading]: the
  /// app's own word for loading, the kit having no strings of its own.
  final String? progressLabel;

  /// Whether this is the spinner of a section on its way.
  bool get loading => message == null;

  static const _iconSize = 28.0;
  static const _smallIconSize = 20.0;
  static const _fadeHeight = 16.0;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final body = _body(context);
    // With a header the page starts as the section's list does, so the
    // title and the header land where they are on the list.
    final top = header.isEmpty ? context.watchContentPadding() : context.watchListPadding().copyWith(bottom: 0);
    // Without the edge button the state reaches down to the bottom of the
    // face; a round face narrows there, so the bottom keeps a list's room
    // and a long message does not scroll under the bezel.
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: action == null
          ? Padding(
              padding: top.copyWith(bottom: context.watchListPadding().bottom),
              child: body,
            )
          : WatchEdgeLayout(padding: top, body: body, edge: (context, overlay) => action.buildButton(overlay)),
    );
  }

  Widget _body(BuildContext context) {
    final title = this.title;
    final gap = context.adaptiveMetrics.gap;
    return Column(
      children: [
        if (title != null) WatchTitle(title),
        if (header.isNotEmpty) ...[
          // The gaps of the list's lead: after the title and after each
          // part of the header, each part as wide as a list row.
          if (title != null) SizedBox(height: gap),
          for (final widget in header) ...[SizedBox(width: double.infinity, child: widget), SizedBox(height: gap)],
        ],
        Expanded(
          child: WatchFadeMask(
            fadeHeight: _fadeHeight,
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(liveRegion: true, child: loading ? _spinner(context) : _state(context)),
                    for (final widget in footer) ...[SizedBox(height: context.adaptiveMetrics.gap * 2), widget],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _spinner(BuildContext context) {
    final hint = this.hint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        WatchSpinner(label: progressLabel!),
        if (hint != null) ...[SizedBox(height: context.adaptiveMetrics.gap * 2), _hint(context, hint)],
      ],
    );
  }

  Widget _state(BuildContext context) {
    final themeData = Theme.of(context);
    // Under a header the state has a list row's room, not the face's: the
    // header already says which list this is, so the message keeps the room.
    final icon = header.isEmpty ? this.icon : null;
    final hint = this.hint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          ExcludeSemantics(
            child: IconTheme.merge(
              data: IconThemeData(
                size: context.isSmallWatch ? _smallIconSize : _iconSize,
                color: themeData.colorScheme.onSurfaceVariant,
              ),
              child: icon,
            ),
          ),
          SizedBox(height: context.isSmallWatch ? context.adaptiveMetrics.gap : context.adaptiveMetrics.gap * 2),
        ],
        MergeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message!,
                textAlign: TextAlign.center,
                style: themeData.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (hint != null) ...[SizedBox(height: context.adaptiveMetrics.gap), _hint(context, hint)],
            ],
          ),
        ),
      ],
    );
  }

  Widget _hint(BuildContext context, String hint) {
    final themeData = Theme.of(context);
    return Text(
      hint,
      textAlign: TextAlign.center,
      style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
    );
  }
}
