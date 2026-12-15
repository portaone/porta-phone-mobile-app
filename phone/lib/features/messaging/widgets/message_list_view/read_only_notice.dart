import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/widgets/widgets.dart';

/// Where the message field would be, for a conversation the user cannot write
/// to - a group too big to reply to, one whose numbers the user holds none of,
/// or one whose number of the user's may not send it - saying why. The
/// messages can still be read.
class ConversationReadOnlyNotice extends StatelessWidget {
  const ConversationReadOnlyNotice({required this.text, required this.identifier, super.key});

  final String text;

  /// The id a flow tells this conversation from one it can write to by.
  final String identifier;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SemanticId(
      identifier: identifier,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: theme.hintColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
            ),
          ],
        ),
      ),
    );
  }
}
