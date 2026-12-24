// ignore_for_file: prefer_const_literals_to_create_immutables, prefer_const_constructors

import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class TileMenuButton extends StatelessWidget {
  const TileMenuButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return SemanticAction.button(
      label: context.l10n.callTileActions_more,
      identifier: callTileMenuId,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: themeData.colorScheme.surface.withAlpha(1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(Icons.more_vert, size: 20, color: themeData.textTheme.labelMedium?.color),
        ),
      ),
    );
  }
}

class CallTileActionsBar extends StatelessWidget {
  const CallTileActionsBar({super.key, required this.actions, this.onMorePressed});

  /// Primary actions to render inline (see [NumberAction.primary]).
  final List<NumberAction> actions;

  /// Opens the overflow menu with the remaining actions; hidden when null.
  final VoidCallback? onMorePressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        for (final action in actions)
          Expanded(
            child: _CallTileAction(
              icon: action.icon,
              label: action.label,
              onTap: action.onTap,
              identifier: action.identifier,
            ),
          ),
        if (onMorePressed != null)
          Expanded(
            child: _CallTileAction(icon: Icons.more_horiz, label: l10n.callTileActions_more, onTap: onMorePressed!),
          ),
      ],
    );
  }
}

class _CallTileAction extends StatelessWidget {
  const _CallTileAction({required this.icon, required this.label, required this.onTap, this.identifier});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return SemanticAction.button(
      identifier: identifier,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: themeData.colorScheme.primary),
              const SizedBox(height: 2),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: themeData.textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Space between the name and whatever is drawn right after it.
const _nameTrailingGap = 6.0;

/// From the row's edge to its avatar.
const _rowStart = 8.0;

class CallTile extends StatefulWidget {
  /// From the avatar to the text: what a row draws under its text, as a
  /// recording's waveform, starts this far after the avatar.
  static const textGap = 8.0;

  const CallTile({
    super.key,
    required this.leading,
    required this.name,
    this.nameTrailing,
    this.subName,
    this.subtitleLeading,
    this.timeLabel,
    this.durationLabel,
    this.durationLeading,
    this.disconnectReason,
    this.onTap,
    this.expanded = false,
    this.expandedContent,
    this.expandedContentOverhang = 0,
    this.onDialPressed,
    this.pick,
    this.dialIcon,
    this.dialIsVideo = false,
    this.gesturesEnabled = true,
    this.dismissible = false,
    this.dismissibleObject,
    this.dismissBackground,
    this.confirmDismiss,
    this.onDismiss,
    required this.callNumbers,
    this.onAudioCallPressed,
    this.onVideoCallPressed,
    this.onTransferPressed,
    this.onChatPressed,
    this.onSendSmsPressed,
    this.onViewContactPressed,
    this.onCallLogPressed,
    this.onCallFrom,
    this.copyNumber,
    this.copyCallId,
    this.identifier,
    this.onDelete,
  });

  final Widget leading;
  final String name;

  /// Drawn right after the name, for a mark that belongs to the person rather
  /// than to the call - a star on a favourite, say. Null on every screen that
  /// has nothing to add there, which is all of them but one.
  final Widget? nameTrailing;
  final String? subName;
  final Widget? subtitleLeading;
  final String? timeLabel;
  final String? durationLabel;

  /// A mark drawn before [durationLabel]: that the call was recorded.
  final Widget? durationLeading;

  final String? disconnectReason;
  final VoidCallback? onTap;
  final bool expanded;

  /// Drawn in the opened row between the row and its actions: the player of
  /// a recorded call.
  final Widget? expandedContent;

  /// How far [expandedContent] starts before the avatar column, into the
  /// row's padding: a player button wider than the avatar then keeps its
  /// whole touch target.
  final double expandedContentOverhang;
  final VoidCallback? onDialPressed;

  /// What this row offers while somebody is being chosen, or null when nobody
  /// is.
  ///
  /// While one is, this replaces the trailing control entirely: not the dial
  /// shortcut, and not the menu behind it either. Left in place that menu
  /// still offered to call, to message and to hand a call over - on a row the
  /// person is here to choose, and on one the purpose refuses it was the only
  /// thing left to press.
  final DestinationPickOffer? pick;
  final IconData? dialIcon;

  /// Whether the trailing dial shortcut places a video call; drives both the
  /// spoken name of the button and which inline call action it supersedes.
  final bool dialIsVideo;

  final bool gesturesEnabled;

  final bool dismissible;
  final Object? dismissibleObject;
  final Widget? dismissBackground;
  final Future<bool?> Function(DismissDirection)? confirmDismiss;
  final VoidCallback? onDismiss;

  final List<String> callNumbers;
  final VoidCallback? onAudioCallPressed;
  final VoidCallback? onVideoCallPressed;
  final VoidCallback? onTransferPressed;
  final VoidCallback? onChatPressed;
  final VoidCallback? onSendSmsPressed;
  final VoidCallback? onViewContactPressed;
  final VoidCallback? onCallLogPressed;
  final void Function(String)? onCallFrom;
  final String? copyNumber;
  final String? copyCallId;
  final VoidCallback? onDelete;

  /// Stable automation id of the row, on the node that carries its words and
  /// its press. The row holds controls of its own (dial, actions), so it cannot
  /// be merged into one node the way a plain button is: the id goes on a node
  /// around the row, which takes the press of its [InkWell], and the dial
  /// button and the actions keep nodes of their own.
  final String? identifier;

  @override
  State<CallTile> createState() => _CallTileState();
}

class _CallTileState extends State<CallTile> {
  late final tileKey = GlobalKey();

  List<NumberAction> buildActions() => buildNumberActions(
    context,
    callNumbers: widget.callNumbers,
    onAudioCallPressed: widget.onAudioCallPressed,
    onVideoCallPressed: widget.onVideoCallPressed,
    onChatPressed: widget.onChatPressed,
    onCallLogPressed: widget.onCallLogPressed,
    onViewContactPressed: widget.onViewContactPressed,
    onTransferPressed: widget.onTransferPressed,
    onSendSmsPressed: widget.onSendSmsPressed,
    onCallFrom: widget.onCallFrom,
    copyNumber: widget.copyNumber,
    copyCallId: widget.copyCallId,
    onDelete: widget.onDelete,
  );

  /// Shows the popup menu. When [overflowOnly] is set, the primary actions that
  /// already sit in the inline bar are filtered out, so the "More" menu never
  /// repeats them. The collapsed-row affordances (long press, trailing button)
  /// pass the full set instead.
  void showMenuPopup({bool overflowOnly = false}) {
    var actions = buildActions();
    if (overflowOnly) actions = actions.where((action) => !action.primary).toList();
    final items = numberActionsToMenu(actions);
    if (items.isEmpty) return;

    showMenu(context: context, position: getPosition(), items: items);
  }

  RelativeRect getPosition() {
    final RenderBox renderBox = tileKey.currentContext!.findRenderObject()! as RenderBox;
    final RenderBox overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    return RelativeRect.fromRect(
      Rect.fromPoints(
        renderBox.localToGlobal(Offset(renderBox.size.width, 0), ancestor: overlay),
        renderBox.localToGlobal(renderBox.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final colorScheme = themeData.colorScheme;

    final actions = buildActions();
    final hasOverflowActions = actions.any((action) => !action.primary);

    // The trailing dial button is a static call shortcut. When expanded, drop the
    // inline call action of the same kind (audio/video) so the bar does not
    // duplicate it; the dial button stays visible and keeps that action.
    final suppressedInlineIcon = widget.onDialPressed == null
        ? null
        : (widget.dialIsVideo ? Icons.videocam_outlined : Icons.call_outlined);
    final primaryActions = actions
        .where((action) => action.primary)
        .where((action) => !(widget.expanded && action.icon == suppressedInlineIcon))
        .toList();

    final Widget nameText = widget.nameTrailing == null
        ? Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: themeData.textTheme.titleMedium)
        : Row(
            spacing: _nameTrailingGap,
            children: [
              Flexible(
                child: Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: themeData.textTheme.titleMedium,
                ),
              ),
              widget.nameTrailing!,
            ],
          );

    final subNameText = widget.subName != null
        ? Text(
            widget.subName!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: themeData.textTheme.labelSmall,
            textHeightBehavior: TextHeightBehavior(applyHeightToFirstAscent: false, applyHeightToLastDescent: false),
          )
        : null;

    final disconnectText = widget.disconnectReason != null
        ? Text(
            widget.disconnectReason!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: themeData.textTheme.labelSmall,
          )
        : null;

    Widget subtitleRow(Widget content) => Row(
      children: [
        if (widget.subtitleLeading != null) ...[widget.subtitleLeading!, const SizedBox(width: 4)],
        Flexible(child: content),
      ],
    );

    final contentColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (subNameText != null) ...[
          nameText,
          subtitleRow(subNameText),
          if (disconnectText != null) ...[const SizedBox(height: 2), disconnectText],
        ] else if (disconnectText == null) ...[
          subtitleRow(nameText),
        ] else ...[
          nameText,
          subtitleRow(disconnectText),
        ],
      ],
    );

    // The opened row's content may start before the row by its overhang; the
    // row and its actions keep their place.
    final overhang = widget.expanded && widget.expandedContent != null ? widget.expandedContentOverhang : 0.0;
    // Always a Padding, so opening the row does not build the avatar and the
    // actions again.
    Widget inset(Widget child) => Padding(
      padding: EdgeInsets.only(left: overhang),
      child: child,
    );

    final tile = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Material(
        color: colorScheme.surface.withAlpha(25),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          splashColor: colorScheme.secondary.withAlpha(50),
          key: tileKey,
          onTap: widget.gesturesEnabled ? widget.onTap : null,
          onLongPress: widget.gesturesEnabled ? () => showMenuPopup() : null,
          child: Padding(
            padding: EdgeInsets.only(left: _rowStart - overhang, top: 8, bottom: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                inset(
                  Row(
                    children: [
                      widget.leading,
                      const SizedBox(width: CallTile.textGap),
                      Expanded(child: contentColumn),
                      if (widget.timeLabel != null)
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(widget.timeLabel!, style: themeData.textTheme.labelSmall),
                            if (widget.durationLabel != null) ...[
                              const SizedBox(height: 2),
                              if (widget.durationLeading == null)
                                Text(widget.durationLabel!, style: themeData.textTheme.labelSmall)
                              else
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 4,
                                  children: [
                                    widget.durationLeading!,
                                    Text(widget.durationLabel!, style: themeData.textTheme.labelSmall),
                                  ],
                                ),
                            ],
                          ],
                        ),
                      const SizedBox(width: 4),
                      if (widget.gesturesEnabled)
                        if (widget.pick != null)
                          ?(widget.pick!.isAnswer
                              ? SemanticAction(
                                  label: widget.pick!.label,
                                  identifier: callTileDialId,
                                  child: IconButton(
                                    onPressed: widget.pick!.onPressed,
                                    icon: Icon(widget.pick!.icon, color: colorScheme.primary),
                                  ),
                                )
                              : null)
                        else if (widget.onDialPressed != null)
                          SemanticAction(
                            label: widget.dialIsVideo
                                ? context.l10n.callTile_SemanticsLabel_videoCall(widget.name)
                                : context.l10n.callTile_SemanticsLabel_call(widget.name),
                            identifier: callTileDialId,
                            child: IconButton(
                              onPressed: widget.onDialPressed,
                              icon: Icon(widget.dialIcon ?? Icons.call, color: colorScheme.primary),
                            ),
                          )
                        else if (actions.isNotEmpty)
                          TileMenuButton(onTap: () => showMenuPopup()),
                    ],
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                  alignment: Alignment.topCenter,
                  child: widget.expanded && widget.gesturesEnabled
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // The content's own blank space is not the row: a tap that
                            // misses its controls must not close the row under them.
                            if (widget.expandedContent != null)
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                excludeFromSemantics: true,
                                onTap: () {},
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 8, right: 8),
                                  child: widget.expandedContent,
                                ),
                              ),
                            inset(
                              Padding(
                                padding: const EdgeInsets.only(top: 4, right: 8),
                                child: CallTileActionsBar(
                                  actions: primaryActions,
                                  onMorePressed: hasOverflowActions ? () => showMenuPopup(overflowOnly: true) : null,
                                ),
                              ),
                            ),
                          ],
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final identifier = widget.identifier;
    final row = identifier == null ? tile : Semantics(container: true, identifier: identifier, child: tile);

    if (!widget.dismissible) return row;

    return Dismissible(
      key: ObjectKey(widget.dismissibleObject ?? this),
      background: widget.dismissBackground,
      confirmDismiss: widget.confirmDismiss,
      onDismissed: widget.onDismiss == null ? null : (_) => widget.onDismiss!(),
      direction: DismissDirection.endToStart,
      child: row,
    );
  }
}
