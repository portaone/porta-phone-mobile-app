import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/models/outbox_attempts.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/attachments.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_body.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_bubble.dart';
import 'package:webtrit_phone/features/messaging/widgets/messaging_popup_menu_item.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/message_state_mark.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_view/group_mms_delivery_sheet.dart';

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
    this.onShare,
    this.onChange,
    this.senderAllowed = true,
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

  /// Throws away a message not sent: one that failed, or one whose files are
  /// still on their way.
  final ValueChanged<GroupMmsOutboxMessageEntry>? onDiscard;

  /// Hands the files of a stored message to another app.
  final ValueChanged<GroupMmsMessage>? onShare;

  /// Takes a failed message back into the bar it was written in, to be
  /// changed - a file taken off - and sent again.
  final ValueChanged<GroupMmsOutboxMessageEntry>? onChange;

  /// Whether the user's number in the group may send group messages. Where it
  /// may not, a failed entry is not offered again - the core would refuse it -
  /// and can only be thrown away.
  final bool senderAllowed;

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
    final l10n = context.l10n;
    final message = widget.message;
    final entry = widget.outboxEntry;
    final failed = message == null && entry != null && entry.isFailed ? entry : null;
    final canRetry = failed != null && widget.senderAllowed && OutboxAttempts.canRetry(failed.failureCode);
    final content = message?.content ?? entry!.content;
    final sender = message?.fromPhoneNumber ?? entry!.fromPhoneNumber;
    final isDeleted = message?.deletedAt != null;
    // A failed message stands among the stored ones at the time it was sent,
    // so it says that time; one on its way is the newest and says none yet.
    final time = message?.createdAt ?? failed?.createdAt;
    // Who the user's own message reached; empty for others' messages and for
    // one the core stored before it kept recipients.
    final recipients = widget.isMine ? message?.recipients ?? const <GroupMmsRecipient>[] : const <GroupMmsRecipient>[];
    final failedRecipients = recipients.where((r) => r.sendingStatus == SendingStatus.notDelivered).toList();
    final notDelivered = failedRecipients.length;
    // The user's own number may not send: one cause for every recipient, said
    // once under the bubble rather than as a count of numbers.
    final senderRefused =
        notDelivered > 0 &&
        failedRecipients.every((r) => r.sendingFailure?.reason == DeliveryFailureReason.senderNotAllowed);
    // Where the user's own message stands: the server's word once it has it,
    // the outbox's before. The cause of a refused sender is the message's; the
    // other causes are each recipient's, in the sheet.
    final sendingStatus = widget.isMine ? message?.sendingStatus ?? entry?.sendingStatus : null;
    final sendingFailure = message != null
        ? (senderRefused ? const DeliveryFailure(DeliveryFailureReason.senderNotAllowed) : null)
        : entry?.sendingFailure;
    // The files of the bubble: of the stored message, or, while it is on its
    // way, of its outbox entry, with how far each has come.
    final attachments = isDeleted ? const <MessageAttachment>[] : message?.attachments ?? const [];
    final outboxFiles = message == null ? entry?.attachments ?? const <OutboxAttachment>[] : const <OutboxAttachment>[];
    final onShare = widget.onShare;
    final onChange = widget.onChange;
    final onDiscard = widget.onDiscard;

    return MessageBubble(
      isMine: widget.isMine,
      decoration: theme.messageDecoration(widget.isMine, widget.isViewedByUser),
      padding: const EdgeInsets.all(12),
      fadeIn: message != null && !widget.isMine && !widget.isViewedByUser,
      // A failed bubble says so, and a tap is the first thing tried on it.
      openOnTap: failed != null || notDelivered > 0,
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
        if (recipients.isNotEmpty)
          MessagingPopupMenuItem(
            identifier: groupMmsMessageMenuDeliveryId,
            onTap: () => context.showModalBottomSheet(builder: (_) => GroupMmsDeliverySheet(recipients: recipients)),
            child: ListTile(
              title: Text(l10n.messaging_MessageView_deliveryDetails),
              leading: const Icon(Icons.info_outline),
              dense: true,
            ),
          ),
        if (message != null && attachments.any((a) => a.status == AttachmentStatus.ready) && onShare != null)
          MessagingPopupMenuItem(
            identifier: chatMessageMenuShareId,
            onTap: () => onShare(message),
            child: ListTile(
              title: Text(l10n.messaging_MessageView_share),
              leading: const Icon(Icons.share_outlined),
              dense: true,
            ),
          ),
        // A failed message goes back into the bar as it was written; not
        // where the number may not send at all, which would be refused again.
        if (failed != null && widget.senderAllowed && onChange != null)
          MessagingPopupMenuItem(
            identifier: chatMessageMenuEditId,
            onTap: () => onChange(failed),
            child: ListTile(
              title: Text(l10n.messaging_MessageView_edit),
              leading: const Icon(Icons.edit_note_outlined),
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
        // A message with files is a while on its way, and can be thrown away
        // at any moment of it: its files stop where they are.
        if (failed == null && message == null && entry != null && outboxFiles.isNotEmpty && onDiscard != null)
          MessagingPopupMenuItem(
            identifier: chatMessageMenuDiscardId,
            onTap: () => onDiscard(entry),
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
          if (attachments.isNotEmpty) ...[
            MessageAttachmentsView(
              attachments: attachments,
              onOpenMedia: (opened) => AttachmentViewer.show(context, attachments, opened),
              conversation: ConversationKind.groupMms,
              sentAt: message?.createdAt,
            ),
            if (content.isNotEmpty) const SizedBox(height: 4),
          ],
          if (outboxFiles.isNotEmpty) ...[
            OutboxAttachmentsView(files: outboxFiles),
            if (content.isNotEmpty) const SizedBox(height: 4),
          ],
          if (isDeleted)
            Text(l10n.messaging_MessageView_deleted, style: theme.subContentStyle)
          // A message of files alone has no text to show.
          else if (content.isNotEmpty || (attachments.isEmpty && outboxFiles.isEmpty))
            MessageBody(text: content, isMine: widget.isMine, style: theme.contentStyle),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (sendingStatus != null)
                MessageSendingMark(
                  status: sendingStatus,
                  // How many it missed, unless the cause is the user's own number.
                  label: notDelivered > 0 && !senderRefused
                      ? l10n.messaging_MessageView_notDeliveredTo(notDelivered)
                      : null,
                ),
              if (time != null) Text(widget.timeFormat.format(time.toLocal()), style: theme.subContentStyle),
            ],
          ),
          if (widget.isMine) MessageSendingReason(failure: sendingFailure, kind: ConversationKind.groupMms),
        ],
      ),
    );
  }
}
