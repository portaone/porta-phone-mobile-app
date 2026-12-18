import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:adaptive_kit/adaptive_kit.dart';

class ScrollToBottomOverlay extends StatelessWidget {
  const ScrollToBottomOverlay({
    required this.child,
    required this.scrolledAway,
    required this.onScrollToBottom,
    super.key,
  });

  final bool scrolledAway;
  final VoidCallback onScrollToBottom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned(bottom: 16, right: 16, child: ScrollToBottomButton(scrolledAway, onScrollToBottom)),
      ],
    );
  }
}

class ScrollToBottomButton extends StatelessWidget {
  const ScrollToBottomButton(this.scrolledAway, this.onTap, {super.key});

  final bool scrolledAway;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The disc and its mark both come from the theme: a white disc under the
    // theme's own icon colour is a blank white circle in the dark theme.
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: 64,
      height: 64,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation.drive(CurveTween(curve: Curves.linear)),
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 1), end: const Offset(0, 0)).animate(animation),
              child: ScaleTransition(scale: animation, child: child),
            ),
          );
        },
        switchInCurve: Curves.bounceOut,
        switchOutCurve: Curves.easeInExpo,
        child: scrolledAway
            ? Container(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4, offset: const Offset(0, 4)),
                  ],
                ),
                margin: const EdgeInsets.all(8),
                child: SemanticAction(
                  label: context.l10n.common_SemanticsLabel_scrollToBottom,
                  identifier: scrollToBottomId,
                  child: IconButton(
                    key: scrollToBottomKey,
                    onPressed: onTap,
                    icon: Icon(Icons.expand_circle_down_outlined, color: colorScheme.onSurface),
                    padding: const EdgeInsets.all(0),
                  ),
                ),
              )
            : const SizedBox(),
      ),
    );
  }
}
