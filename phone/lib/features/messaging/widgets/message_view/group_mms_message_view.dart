import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/messaging/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/models/outbox_attempts.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_body.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_bubble.dart';
import 'package:webtrit_phone/features/messaging/widgets/messaging_popup_menu_item.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_state_mark.dart';

/// One message of a group: a stored [message], or an [outboxEntry] not sent
/// yet. Others' messages carry the sender's number, since in a group the
/// bubble's side alone does not say who wrote it. An entry that failed says
/// so and why, and offers to send it again or to throw it away, as a chat
/// message does.
class GroupMmsMessageView extends StatefulWidget {
  const GroupMmsMessageView({
    required this.isMine,
    required this.showSender,
    required this.timeFormat,
    this.message,
    this.outboxEntry,
    this.isViewedByUser = false,
    this.onRendered,
    this.onRetry,
    this.onDiscard,
    super.key,
  }) : assert(message != null || outboxEntry != null);

  final bool isMine;

  /// Whether the sender's number heads the bubble: the first of a run from one sender.
  final bool showSender;

  final DateFormat timeFormat;
  final GroupMmsMessage? message;
  final GroupMmsOutboxMessageEntry? outboxEntry;
  final bool isViewedByUser;

  /// Called once the bubble is on screen, which is what counts as read.
  final VoidCallback? onRendered;

  final ValueChanged<GroupMmsOutboxMessageEntry>? onRetry;
  final ValueChanged<GroupMmsOutboxMessageEntry>? onDiscard;

  @override
  State<GroupMmsMessageView> createState() => _GroupMmsMessageViewState();
}

class _GroupMmsMessageViewState extends State<GroupMmsMessageView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onRendered?.call());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = context.l10n;
    final message = widget.message;
    final entry = widget.outboxEntry;
    final failed = message == null && entry != null && entry.isFailed ? entry : null;
    final canRetry = failed != null && OutboxAttempts.canRetry(failed.failureCode);
    final content = message?.content ?? entry!.content;
    final sender = message?.fromPhoneNumber ?? entry!.fromPhoneNumber;
    final isDeleted = message?.deletedAt != null;
    // A failed message stands among the stored ones at the time it was sent,
    // so it says that time; one on its way is the newest and says none yet.
    final time = message?.createdAt ?? failed?.createdAt;

    return MessageBubble(
      isMine: widget.isMine,
      decoration: theme.messageDecoration(widget.isMine, widget.isViewedByUser),
      padding: const EdgeInsets.all(12),
      fadeIn: message != null && !widget.isMine && !widget.isViewedByUser,
      // A failed bubble says so, and a tap is the first thing tried on it.
      openOnTap: failed != null,
      actions: [
        if (content.isNotEmpty && !isDeleted)
          PopupMenuItem(
            onTap: () => Clipboard.setData(ClipboardData(text: content)),
            child: ListTile(
              title: Text(l10n.messaging_MessageView_textcopy),
              leading: const Icon(Icons.copy_rounded),
              dense: true,
            ),
          ),
        if (failed != null && canRetry)
          MessagingPopupMenuItem(
            identifier: chatMessageMenuRetryId,
            onTap: () => widget.onRetry?.call(failed),
            child: ListTile(
              title: Text(l10n.messaging_MessageView_retry),
              leading: const Icon(Icons.refresh),
              dense: true,
            ),
          ),
        if (failed != null)
          MessagingPopupMenuItem(
            identifier: chatMessageMenuDiscardId,
            onTap: () => widget.onDiscard?.call(failed),
            child: ListTile(
              title: Text(l10n.messaging_MessageView_delete),
              leading: const Icon(Icons.close),
              dense: true,
            ),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showSender && !widget.isMine) ...[
            Text(sender, style: theme.userNameStyle),
            const SizedBox(height: 4),
          ],
          if (isDeleted)
            Text(l10n.messaging_MessageView_deleted, style: theme.subContentStyle)
          else
            MessageBody(text: content, isMine: widget.isMine, style: theme.contentStyle),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (failed != null) ...[
                MessageStateMark(
                  identifier: chatMessageStateFailedId,
                  child: Icon(Icons.error_outline, color: colorScheme.error, size: 12),
                ),
                const SizedBox(width: 2),
                Text(
                  l10n.messaging_MessageView_notSent,
                  style: theme.subContentStyle.copyWith(color: colorScheme.error),
                ),
                const SizedBox(width: 4),
              ] else if (widget.isMine && message != null) ...[
                Text(message.sendingStatus.nameL10n(context), style: theme.subContentStyle),
                const SizedBox(width: 4),
              ] else if (widget.isMine)
                MessageStateMark(
                  identifier: chatMessageStatePendingId,
                  child: CircularProgressTemplate(color: colorScheme.onSurface, size: 12, width: 1),
                ),
              if (time != null) Text(widget.timeFormat.format(time.toLocal()), style: theme.subContentStyle),
            ],
          ),
          if (notSentReason(l10n, failed?.failureCode) case final reason?)
            Text(reason, style: theme.subContentStyle.copyWith(color: colorScheme.error)),
        ],
      ),
    );
  }
}
