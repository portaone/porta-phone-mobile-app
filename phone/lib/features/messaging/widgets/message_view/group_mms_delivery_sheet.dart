import 'package:material_ui/material_ui.dart';

import 'package:webtrit_phone/features/messaging/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_state_mark.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';

/// Each recipient of the user's own group message with its delivery status,
/// and why it did not reach those it failed for. "Sent" mostly means the
/// carrier confirmed nothing, which MMS carriers often do not.
class GroupMmsDeliverySheet extends StatelessWidget {
  const GroupMmsDeliverySheet({required this.recipients, super.key});

  final List<GroupMmsRecipient> recipients;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(l10n.messaging_GroupMmsDeliverySheet_title, style: theme.textTheme.titleMedium),
          ),
          for (final recipient in recipients) _RecipientTile(recipient: recipient),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _RecipientTile extends StatelessWidget {
  const _RecipientTile({required this.recipient});

  final GroupMmsRecipient recipient;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final failed = recipient.sendingStatus == SendingStatus.notDelivered;
    final reason = sendingFailureText(context.l10n, recipient.sendingFailure, kind: ConversationKind.groupMms);

    return ListTile(
      leading: Icon(switch (recipient.sendingStatus) {
        SendingStatus.delivered => Icons.done_all,
        SendingStatus.sent => Icons.done,
        SendingStatus.pending || SendingStatus.waiting => Icons.schedule,
        SendingStatus.notSent => Icons.error_outline,
        SendingStatus.notDelivered => Icons.error_outline,
      }, color: failed ? colorScheme.error : colorScheme.tertiary),
      title: Text(recipient.phoneNumber),
      subtitle: Text(
        reason ?? recipient.sendingStatus.nameL10n(context),
        style: failed ? TextStyle(color: colorScheme.error) : null,
      ),
    );
  }
}
