import 'package:flutter/widgets.dart';

/// What the user is composing in one conversation, the same whatever its
/// kind: the text in the field.
///
/// It drives [ComposeBar] the way a [TextEditingController] drives a field:
/// the view that owns the conversation makes it, hands it to the bar and
/// disposes it. What only one kind of conversation has - the message a chat
/// message answers or changes - stays with that kind's view.
class ComposeController {
  /// The field the message is written in.
  final input = TextEditingController();

  /// The text to send: trimmed, or null when there is nothing to send.
  String? get content {
    final content = input.text.trim();
    return content.isEmpty ? null : content;
  }

  /// Empties the field.
  void clearText() => input.text = '';

  void dispose() => input.dispose();
}
