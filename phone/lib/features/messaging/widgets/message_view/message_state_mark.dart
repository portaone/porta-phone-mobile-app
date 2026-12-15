import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/l10n/l10n.dart';

/// The mark of where one of the user's own messages stands, as an empty node
/// of the bubble's whose id is that state: a flow on the device waits for a
/// message to go out or to fail by it, without reading a translation. The
/// words of a failed mark stay beside it and are read out with the bubble.
/// One for chat, SMS and group bubbles.
class MessageStateMark extends StatelessWidget {
  const MessageStateMark({required this.identifier, required this.child, super.key});

  final String identifier;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: ValueKey(identifier),
      container: true,
      identifier: identifier,
      child: ExcludeSemantics(child: child),
    );
  }
}

/// Why a message was not sent, under the "Not sent" of its bubble, where the
/// core's refusal ([OutboxAttempts.refusedCodes]) says something the user can
/// act on; null otherwise. For a message of any kind of conversation.
String? notSentReason(AppLocalizations l10n, String? failureCode) {
  return switch (failureCode) {
    'group_mms_toll_free' => l10n.messaging_MessageView_notSentGroupMmsTollFree,
    'group_mms_too_large' => l10n.messaging_MessageListView_groupMmsReadOnly,
    'group_mms_not_supported' => l10n.messaging_MessageView_notSentGroupMmsNotSupported,
    _ => null,
  };
}
