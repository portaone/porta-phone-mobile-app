// ignore_for_file: unused_import

import 'package:material_ui/material_ui.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/app_time.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

class SmsConversationsTile extends StatefulWidget {
  const SmsConversationsTile({
    required this.conversation,
    required this.lastMessage,
    required this.userId,
    required this.timeOrDateFormat,
    super.key,
  });

  final SmsConversation conversation;
  final SmsMessage? lastMessage;
  final String userId;
  final TimeOrDateFormat timeOrDateFormat;

  @override
  State<SmsConversationsTile> createState() => _SmsConversationsTileState();
}

class _SmsConversationsTileState extends State<SmsConversationsTile> {
  void onTap() {
    context.router.navigate(
      SmsConversationScreenPageRoute(
        firstNumber: widget.conversation.firstPhoneNumber,
        secondNumber: widget.conversation.secondPhoneNumber,
      ),
    );
  }

  Future<bool> onDismiss(_) async {
    final confirmed = await ConfirmDialog.showDangerous(
      context,
      title: context.l10n.messaging_DeleteConversationDialog_title,
      content: context.l10n.messaging_DeleteConversationDialog_content,
    );
    if (confirmed != true) return false;
    if (!mounted) return false;
    // Queued: the conversation is out of the list at once, the core is told
    // when it can be.
    await context.read<ConversationOutboxRepository>().enqueue(
      ConversationKind.sms,
      widget.conversation.id,
      ConversationOutboxActionType.delete,
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    // Read on the tile's own build, not inside the numbers builder below, and
    // only this row's answer - see the chat tile.
    final muted = context.select<ConversationUserSettingsCubit?, bool>(
      (cubit) => cubit?.state.isSmsConversationMuted(widget.conversation.id) ?? false,
    );

    return ConversationOnScreenMark(
      conversation: (kind: ConversationKind.sms, id: widget.conversation.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Material(
          color: Theme.of(context).cardColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: UserSmsNumbersBuilder(
            builder: (context, List<String> numbers, {required loading}) {
              final firstNumber = widget.conversation.firstPhoneNumber;
              final secondNumber = widget.conversation.secondPhoneNumber;
              String? userNumber;
              userNumber = numbers.firstWhereOrNull((e) => e == firstNumber || e == secondNumber);
              String? recipientNumber;
              if (userNumber != null) recipientNumber = firstNumber == userNumber ? secondNumber : firstNumber;

              return Dismissible(
                key: ValueKey(widget.conversation),
                direction: DismissDirection.endToStart,
                crossAxisEndOffset: 0.5,
                dismissThresholds: const {DismissDirection.endToStart: 0.6},
                background: Container(
                  color: Colors.red,
                  transform: Matrix4.translationValues(MediaQuery.of(context).size.width * 0.4, 0, 0),
                  child: const Icon(Icons.delete_forever, color: Colors.white),
                ),
                confirmDismiss: onDismiss,
                child: ListTile(
                  leading: leading(recipientNumber),
                  title: title(recipientNumber, muted),
                  subtitle: subtitle(userNumber),
                  onTap: onTap,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget leading(String? recipientNumber) {
    final text = recipientNumber?.substring(recipientNumber.length - 2) ?? '';
    return LeadingAvatar(username: text, radius: 20);
  }

  Widget title(String? recipientNumber, bool muted) {
    final lastMessage = widget.lastMessage;

    return Row(
      children: [
        Expanded(
          child: Text(recipientNumber ?? '', style: const TextStyle(overflow: TextOverflow.ellipsis)),
        ),
        if (muted) const NotificationMutedIndicator(),
        const SizedBox(width: 4),
        if (lastMessage != null)
          Text(widget.timeOrDateFormat.format(lastMessage.createdAt), style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget subtitle(String? userNumber) {
    final theme = Theme.of(context);
    final textStyle = TextStyle(
      overflow: TextOverflow.ellipsis,
      fontSize: 12,
      color: theme.textTheme.bodyMedium?.color,
      fontFamily: theme.textTheme.bodyMedium?.fontFamily,
    );
    final lastMessage = widget.lastMessage;

    return Row(
      children: [
        if (lastMessage != null) ...[
          ConversationPreviewThumbnail(attachments: lastMessage.attachments, textStyle: textStyle),
          Expanded(
            child: FormattedText(
              text: lastMessage.attachments.textOr(context.l10n, lastMessage.content),
              style: textStyle,
              quoteDecoration: theme.strongQuoteDecoration(true),
              // A preview of the conversation: a tap opens the conversation, not a link in it.
              interactive: false,
              textWidthBasis: TextWidthBasis.longestLine,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ] else
          Expanded(child: Text(context.l10n.messaging_Conversations_tile_empty, style: textStyle)),
        BlocBuilder<UnreadCountCubit, UnreadCountState>(
          builder: (context, state) {
            final count = state.unreadCountForSmsConversation(widget.conversation.id);
            if (count == 0) return const SizedBox();

            // The badge is silent by itself; the count is said here, on the
            // last thing the tile draws, so it lands after the name of the
            // conversation rather than inside it.
            return Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Semantics(
                label: context.l10n.common_SemanticsValue_unreadCount(count),
                child: CountBadge(count: count),
              ),
            );
          },
        ),
      ],
    );
  }
}
