import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'popup_menu.dart';

/// One in-call action button (mute, hold, hangup, ...).
///
/// The former `Tooltip(TextButton(Icon))` shape left the spoken name on a
/// node without the action: a button widget forms its own semantics container
/// and the tooltip's label does not merge into it, so screen readers
/// announced a bare "button". This widget owns the whole accessibility
/// contract instead - the spoken [label], the stable [identifier] and the
/// tap action end up on a single node, while the visual long-press tooltip
/// is kept but excluded from semantics.
class CallActionButton extends StatelessWidget {
  const CallActionButton({
    super.key,
    required this.label,
    this.identifier,
    this.stateIdentifier,
    this.onPressed,
    this.statesController,
    this.style,
    required this.child,
  });

  /// Spoken name; also shown as the visual long-press tooltip.
  final String label;

  /// Stable automation id (see the `...Id` constants in keys.dart).
  final String? identifier;

  /// Stable automation id of the state the button shows, for a button that
  /// toggles (on hold, muted): present only while that state holds. It is an
  /// empty node of its own beside the button, so the button keeps one id for
  /// both states and a flow reads the state without reading the translated
  /// label.
  final String? stateIdentifier;

  final VoidCallback? onPressed;
  final WidgetStatesController? statesController;
  final ButtonStyle? style;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final button = SemanticAction(
      label: label,
      identifier: identifier,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: TextButton(onPressed: onPressed, statesController: statesController, style: style, child: child),
      ),
    );
    final state = stateIdentifier;
    // The same shape with the state or without it, so the button stays
    // mounted when it is pressed and a screen reader keeps its focus on it.
    // The state node is beside the button, not in it: the button merges its
    // subtree into one node, which would take an empty node in and lose its
    // id. It lies under the button, so a touch finds the button, and is keyed
    // by the state, as iOS keeps the id an element was made with.
    return Stack(
      // The button is sized exactly as without the state node.
      fit: StackFit.passthrough,
      children: [
        if (state != null)
          Positioned.fill(
            child: Semantics(key: ValueKey(state), container: true, identifier: state, child: const SizedBox.expand()),
          ),
        button,
      ],
    );
  }
}

/// The popup-menu flavor of [CallActionButton] (transfer, audio device).
///
/// The styling [TextButton] opens the menu itself: after the semantics merge
/// its handler is the node's tap action, and a decorative no-op there would
/// leave assistive technology activating nothing (while pointer taps keep
/// working - which is exactly how such a defect stays unnoticed).
class CallActionMenuButton<T> extends StatefulWidget {
  const CallActionMenuButton({
    super.key,
    required this.label,
    this.identifier,
    this.enabled = true,
    required this.items,
    this.onSelected,
    this.onOpened,
    this.onCanceled,
    this.offset = Offset.zero,
    this.position,
    this.statesController,
    this.style,
    required this.child,
  });

  /// Spoken name; also shown as the visual long-press tooltip.
  final String label;

  /// Stable automation id (see the `...Id` constants in keys.dart).
  final String? identifier;

  /// Whether the trigger reacts. A trigger with no items is inert regardless:
  /// an empty menu opens nothing, so it must not announce an action either.
  final bool enabled;

  final List<PopupMenuEntry<T>> items;
  final PopupMenuItemSelected<T>? onSelected;

  /// The menu opened; [onCanceled] - it closed with nothing chosen.
  final VoidCallback? onOpened;
  final PopupMenuCanceled? onCanceled;

  final Offset offset;

  /// Where the menu opens against the trigger; over it unless said otherwise.
  final PopupMenuPosition? position;
  final WidgetStatesController? statesController;
  final ButtonStyle? style;
  final Widget child;

  @override
  State<CallActionMenuButton<T>> createState() => _CallActionMenuButtonState<T>();
}

class _CallActionMenuButtonState<T> extends State<CallActionMenuButton<T>> {
  final _menuKey = GlobalKey<PopupMenuButtonState<T>>();

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && widget.items.isNotEmpty;
    return SemanticAction(
      label: widget.label,
      identifier: widget.identifier,
      child: Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: CallPopupMenuButton<T>(
          menuKey: _menuKey,
          enabled: enabled,
          items: widget.items,
          onSelected: widget.onSelected,
          onOpened: widget.onOpened,
          onCanceled: widget.onCanceled,
          offset: widget.offset,
          position: widget.position,
          child: TextButton(
            onPressed: enabled ? () => _menuKey.currentState?.showButtonMenu() : null,
            statesController: widget.statesController,
            style: widget.style,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// The hangup control, shared by the portrait grid row and the landscape
/// hangup zone so its key, automation id, spoken name, glyph and themed style
/// can never drift between the orientations.
class CallHangupButton extends StatelessWidget {
  const CallHangupButton({super.key = callActionsHangupKey, required this.onPressed, this.style, this.label});

  final VoidCallback? onPressed;
  final ButtonStyle? style;

  /// What the button ends, where that is not just this call: while a room
  /// stands it ends the room, and a screen reader saying "hang up" would not
  /// say that.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return CallActionButton(
      identifier: callActionsHangupId,
      label: label ?? context.l10n.call_CallActionsTooltip_hangup,
      onPressed: onPressed,
      style: style,
      child: Icon(Icons.call_end, size: Theme.of(context).textTheme.headlineMedium!.fontSize),
    );
  }
}

/// The control that closes the in-call keypad, shared the same way as
/// [CallHangupButton]: the portrait grid renders it in the hangup row, the
/// landscape hangup zone under the hangup.
class CallHideKeypadButton extends StatelessWidget {
  const CallHideKeypadButton({super.key = callActionsHideKeypadKey, required this.onPressed, this.style});

  final VoidCallback? onPressed;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    return CallActionButton(
      identifier: callActionsHideKeypadId,
      label: context.l10n.call_CallActionsTooltip_hideKeypad,
      onPressed: onPressed,
      style: style,
      child: Icon(Icons.dialpad, size: Theme.of(context).textTheme.headlineMedium!.fontSize),
    );
  }
}
