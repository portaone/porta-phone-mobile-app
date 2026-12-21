import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// The row of a conversation's info that opens all its pictures, videos and
/// files, laid out as the notifications row above it.
class ConversationMediaEntryRow extends StatelessWidget {
  const ConversationMediaEntryRow({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SemanticAction(
      identifier: conversationMediaOpenId,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.perm_media_outlined),
        title: Text(context.l10n.messaging_ConversationMedia_title),
        onTap: onTap,
      ),
    );
  }
}
