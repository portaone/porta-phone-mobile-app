import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// A first message to numbers that have no conversation yet - still going
/// out, or given up on. Opens the conversation by its numbers, where the
/// message is seen going and, once it failed, sent again or thrown away.
class SmsDraftTile extends StatelessWidget {
  const SmsDraftTile({required this.draft, super.key});

  final SmsListDraft draft;

  void _onTap(BuildContext context) {
    final PageRouteInfo route = switch (draft) {
      SmsListSmsDraft(:final entry) => SmsConversationScreenPageRoute(
        firstNumber: entry.fromPhoneNumber,
        secondNumber: entry.toPhoneNumber,
        recipientId: entry.recepientId,
      ),
    };
    context.router.navigate(route);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = context.l10n;
    final entry = switch (draft) {
      SmsListSmsDraft(:final entry) => entry,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: theme.cardColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        // Named by its own text: the number and the state of the message.
        child: SemanticAction(
          identifier: conversationsDraftId(entry.idKey),
          child: ListTile(
            leading: const CircleAvatar(radius: 20, child: Icon(Icons.person_outline)),
            title: Text(entry.toPhoneNumber, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Row(
              children: [
                if (draft.failed) ...[
                  Icon(Icons.error_outline, color: colorScheme.error, size: 14),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    draft.failed ? l10n.messaging_MessageView_notSent : draft.content,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: draft.failed ? colorScheme.error : null),
                  ),
                ),
                if (!draft.failed) CircularProgressTemplate(color: colorScheme.onSurface, size: 12, width: 1),
              ],
            ),
            onTap: () => _onTap(context),
          ),
        ),
      ),
    );
  }
}
