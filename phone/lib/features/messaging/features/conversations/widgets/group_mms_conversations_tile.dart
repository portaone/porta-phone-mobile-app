import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// A group MMS conversation in the SMS tab's list: the other numbers, two of
/// them and how many more, under a group icon so it is told from a
/// one-to-one row at a glance.
class GroupMmsConversationsTile extends StatelessWidget {
  const GroupMmsConversationsTile({
    required this.conversation,
    required this.lastMessage,
    required this.timeOrDateFormat,
    super.key,
  });

  final GroupMmsConversation conversation;
  final GroupMmsMessage? lastMessage;
  final TimeOrDateFormat timeOrDateFormat;

  void _onTap(BuildContext context) {
    context.router.navigate(GroupMmsConversationScreenPageRoute(conversationId: conversation.id));
  }

  /// "Delete for me", as on the group's screen and as the SMS row deletes.
  Future<bool> _onDismiss(BuildContext context) async {
    final confirmed = await ConfirmDialog.showDangerous(
      context,
      title: context.l10n.messaging_GroupMmsInfo_deleteAsk,
      content: context.l10n.messaging_GroupMmsInfo_deleteAskContent,
    );
    if (confirmed != true || !context.mounted) return false;
    // What the user wrote to the group and is not sent yet goes too: sent after
    // the delete, it would bring the group straight back.
    await context.read<GroupMmsOutboxRepository>().deleteOutboxMessagesOfGroup(
      conversation.id,
      conversation.phoneNumbers,
    );
    if (!context.mounted) return false;
    await context.read<ConversationOutboxRepository>().enqueue(
      ConversationKind.groupMms,
      conversation.id,
      ConversationOutboxActionType.clear,
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.select<ConversationUserSettingsCubit?, bool>(
      (cubit) => cubit?.state.isGroupMmsConversationMuted(conversation.id) ?? false,
    );
    final count = context.select<UnreadCountCubit?, int>(
      (cubit) => cubit?.state.unreadCountForGroupMmsConversation(conversation.id) ?? 0,
    );
    final lastMessage = this.lastMessage;
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(overflow: TextOverflow.ellipsis);

    return ConversationOnScreenMark(
      conversation: (kind: ConversationKind.groupMms, id: conversation.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Material(
          color: theme.cardColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: UserSmsNumbersBuilder(
            builder: (context, List<String> numbers, {required loading}) {
              final title = conversation.title(numbers);

              // Named by its own text: the numbers, the time and the last message.
              final tile = SemanticAction(
                identifier: conversationsGroupMmsId(conversation.id),
                child: ListTile(
                  leading: Semantics(
                    label: context.l10n.messaging_SemanticsLabel_groupMms,
                    child: const CircleAvatar(radius: 20, child: Icon(Icons.group_outlined)),
                  ),
                  title: Row(
                    children: [
                      Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (muted) const NotificationMutedIndicator(),
                      const SizedBox(width: 4),
                      if (lastMessage != null)
                        Text(timeOrDateFormat.format(lastMessage.createdAt), style: theme.textTheme.labelSmall),
                    ],
                  ),
                  subtitle: Row(
                    children: [
                      if (lastMessage != null)
                        ConversationPreviewThumbnail(attachments: lastMessage.attachments, textStyle: subtitleStyle),
                      Expanded(
                        child: Text(
                          lastMessage != null ? _preview(context.l10n, lastMessage, numbers) : '',
                          maxLines: 1,
                          style: subtitleStyle,
                        ),
                      ),
                      if (count > 0)
                        // The badge is silent by itself; see the SMS row.
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Semantics(
                            label: context.l10n.common_SemanticsValue_unreadCount(count),
                            child: CountBadge(count: count),
                          ),
                        ),
                    ],
                  ),
                  onTap: () => _onTap(context),
                ),
              );
              return Dismissible(
                key: ValueKey(conversation),
                direction: DismissDirection.endToStart,
                crossAxisEndOffset: 0.5,
                dismissThresholds: const {DismissDirection.endToStart: 0.6},
                background: Container(
                  color: Colors.red,
                  transform: Matrix4.translationValues(MediaQuery.of(context).size.width * 0.4, 0, 0),
                  child: const Icon(Icons.delete_forever, color: Colors.white),
                ),
                confirmDismiss: (_) => _onDismiss(context),
                child: tile,
              );
            },
          ),
        ),
      ),
    );
  }

  /// The last message with its sender, the way the core's push shows it: in a
  /// group the text alone does not say who wrote it. The user's own are bare.
  /// A message of files alone is said by its files.
  static String _preview(AppLocalizations l10n, GroupMmsMessage message, List<String> userNumbers) {
    final text = message.attachments.textOr(l10n, message.content);
    if (userNumbers.contains(message.fromPhoneNumber)) return text;
    return '${message.fromPhoneNumber}: $text';
  }
}
