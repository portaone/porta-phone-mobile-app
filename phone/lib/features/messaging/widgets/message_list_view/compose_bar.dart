import 'package:material_ui/material_ui.dart';

import 'compose_controller.dart';
import 'message_text_field.dart';

/// The bar a message is written in, the same for every kind of conversation:
/// what the message answers, changes or passes on ([exchange]) above the field
/// of [compose].
class ComposeBar extends StatelessWidget {
  const ComposeBar({
    required this.compose,
    required this.onSend,
    this.onChanged,
    this.maxLength,
    this.exchange,
    this.showField = true,
    super.key,
  });

  final ComposeController compose;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final int? maxLength;

  /// The bar above the field while a message is answered, changed or passed
  /// on; null when the text is a message of its own.
  final Widget? exchange;

  /// False while there is nothing to write: a message passed on goes as it is,
  /// confirmed from [exchange].
  final bool showField;

  @override
  Widget build(BuildContext context) {
    return Column(
      // The bar is as tall as what it holds; a scaffold offers its bottom bar
      // the whole height of the screen.
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: _exchangeTransition,
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeOut,
          child: exchange ?? const SizedBox(),
        ),
        if (showField)
          MessageTextField(controller: compose.input, onSend: onSend, onChanged: onChanged, maxLength: maxLength),
      ],
    );
  }

  static Widget _exchangeTransition(Widget child, Animation<double> animation) {
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.linear)),
      child: SizeTransition(sizeFactor: animation, child: child),
    );
  }
}
