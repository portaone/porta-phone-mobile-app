import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// The message input with the send arrow that appears next to it.
///
/// The arrow follows what is in the field, whoever put it there: typing shows
/// it, choosing to edit a message shows it, sending takes it away.
class MessageTextField extends StatefulWidget {
  const MessageTextField({
    required this.controller,
    required this.onSend,
    this.onChanged,
    this.maxLength,
    this.sendableEmpty = false,
    this.sendEnabled = true,
    this.leading,
    this.trailing,
    super.key,
  });

  final TextEditingController controller;
  final Function() onSend;
  final void Function(String)? onChanged;
  final int? maxLength;

  /// Whether the message can go with no text: it carries files.
  final bool sendableEmpty;

  /// Whether what is there may be sent now. Off, the arrow stays in its place
  /// and cannot be pressed: the message is still being put together.
  final bool sendEnabled;

  /// What stands before the field: the control that attaches files.
  final Widget? leading;

  /// What stands after the field while there is nothing to send, in the place
  /// the send arrow takes once there is: the control that records a voice
  /// message. The two are never there together. As wide and as tall as the
  /// arrow with its gap, so the bar does not jump between them.
  final Widget? trailing;

  @override
  State<MessageTextField> createState() => _MessageTextFieldState();
}

/// Side of the send arrow, and with it the height of the whole row.
const double _sendSide = 48;

class _MessageTextFieldState extends State<MessageTextField> {
  late bool _hasMessage = _fieldHasMessage;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncSendArrow);
  }

  @override
  void didUpdateWidget(MessageTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncSendArrow);
      widget.controller.addListener(_syncSendArrow);
      _syncSendArrow();
    }
    if (oldWidget.sendableEmpty != widget.sendableEmpty) _syncSendArrow();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncSendArrow);
    super.dispose();
  }

  /// Whitespace alone is nothing to send - the conversation trims it away
  /// before it goes out, so the arrow must not promise otherwise.
  bool get _fieldHasMessage => widget.sendableEmpty || widget.controller.text.trim().isNotEmpty;

  void _syncSendArrow() {
    if (_hasMessage == _fieldHasMessage) return;
    setState(() => _hasMessage = _fieldHasMessage);
  }

  void _send() {
    if (widget.sendEnabled && _fieldHasMessage) widget.onSend();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ClipRRect(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        color: colorScheme.surface.withAlpha(200),
        child: Row(
          children: [
            ?widget.leading,
            Expanded(
              // The hint is the only name the field has, and it is gone as
              // soon as there is something to read out. Merged, so the name
              // and the id land on the field itself rather than on a wrapper
              // above it - nothing in the decoration can be pressed.
              child: MergeSemantics(
                child: Semantics(
                  label: context.l10n.messaging_SemanticsLabel_message,
                  identifier: messageInputId,
                  child: TextFormField(
                    keyboardType: TextInputType.multiline,
                    textCapitalization: .sentences,
                    maxLines: 4,
                    minLines: 1,
                    maxLength: widget.maxLength,
                    textInputAction: .newline,
                    controller: widget.controller,
                    onFieldSubmitted: (_) => _send(),
                    onChanged: widget.onChanged,
                    decoration: InputDecoration(
                      hintText: context.l10n.messaging_MessageField_hint,
                      // A touch target's height: wide as the field is, a shorter one
                      // is still reported as a small target. The padding brings one
                      // line of the default text there, and keeps it centred; the
                      // constraint holds the height for a smaller brand font. The
                      // bar is this tall anyway, for the send arrow.
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
                      isDense: true,
                      isCollapsed: true,
                      counterText: '',
                      border: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
              ),
            ),
            _TrailingSwitch(
              showSend: _hasMessage,
              trailing: widget.trailing,
              send: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: SemanticAction(
                  label: context.l10n.messaging_SemanticsLabel_send,
                  identifier: messageSendId,
                  child: IconButton(
                    onPressed: widget.sendEnabled ? _send : null,
                    // A bare arrow was a target of half this.
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: _sendSide, minHeight: _sendSide),
                    // Off, it takes the colour a button that is off has.
                    icon: Icon(Icons.send, size: 24, color: widget.sendEnabled ? colorScheme.primary : null),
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

/// What stands after the field: the send arrow while there is something to
/// send, else [trailing].
///
/// With no [trailing] the arrow grows out of an empty slot, slowly and with a
/// bounce. With one - the microphone - the two swap in the same place, and
/// that way of changing made a long muddy blend of two icons; they swap
/// quickly instead, one shrinking away as the other pops in.
class _TrailingSwitch extends StatelessWidget {
  const _TrailingSwitch({required this.showSend, required this.send, this.trailing});

  final bool showSend;
  final Widget send;
  final Widget? trailing;

  static const _swap = Duration(milliseconds: 140);

  static Widget _pop(Widget child, Animation<double> animation) {
    return ScaleTransition(
      scale: Tween<double>(begin: 0.6, end: 1).animate(animation),
      child: FadeTransition(opacity: animation, child: child),
    );
  }

  /// The default layout, with the control on its way out taken out of
  /// touch and of the semantics tree while it fades: only the one coming in
  /// can be pressed, and a screen reader or a test never finds both.
  static Widget _layout(Widget? current, List<Widget> previous) {
    return Stack(
      alignment: Alignment.center,
      children: [
        for (final child in previous) IgnorePointer(child: ExcludeSemantics(child: child)),
        ?current,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    if (trailing == null) {
      return AnimatedCrossFade(
        duration: const Duration(milliseconds: 600),
        sizeCurve: Curves.elasticOut,
        // The empty side keeps the height of the arrow, so the bar does
        // not jump on the first letter typed and back down when the
        // message goes out - only the width changes.
        firstChild: const SizedBox(width: 8, height: _sendSide),
        secondChild: send,
        crossFadeState: showSend ? CrossFadeState.showSecond : CrossFadeState.showFirst,
      );
    }
    return AnimatedSwitcher(
      duration: _swap,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: _pop,
      layoutBuilder: _layout,
      child: KeyedSubtree(key: ValueKey(showSend), child: showSend ? send : trailing),
    );
  }
}
