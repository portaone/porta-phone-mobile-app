import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// A first message to a participant with no chat yet - still going out, or
/// given up on. Opens the chat with the participant, where the message is
/// seen going and, once it failed, sent again or thrown away.
class ChatDraftTile extends StatelessWidget {
  const ChatDraftTile({required this.draft, super.key});

  final ChatListDraft draft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = context.l10n;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: theme.cardColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ContactInfoBuilder(
          source: ContactSourceId(ContactSourceType.external, draft.participantId),
          // Named by its own text: the contact and the state of the message.
          builder: (context, contact) => SemanticAction(
            identifier: conversationsDraftId(draft.entry.idKey),
            child: ListTile(
              leading: LeadingAvatar(
                username: contact?.displayTitle,
                thumbnail: contact?.thumbnail,
                thumbnailUrl: contact?.thumbnailUrl,
                radius: 20,
              ),
              title: Text(
                contact?.displayTitle ?? l10n.messaging_ParticipantName_unknown,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Row(
                children: [
                  if (draft.failed) ...[
                    Icon(Icons.error_outline, color: colorScheme.error, size: 14),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      draft.failed
                          ? l10n.messaging_MessageView_notSent
                          : draft.entry.attachments.textOr(l10n, draft.entry.content),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: draft.failed ? colorScheme.error : null),
                    ),
                  ),
                  if (!draft.failed) CircularProgressTemplate(color: colorScheme.onSurface, size: 12, width: 1),
                ],
              ),
              onTap: () => context.router.navigate(ChatConversationScreenPageRoute(participantId: draft.participantId)),
            ),
          ),
        ),
      ),
    );
  }
}
