import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'message_body.dart';
import 'message_bubble.dart';

import 'package:webtrit_phone/features/messaging/widgets/message_view/message_state_mark.dart';

enum NameViewMode { none, show }

enum AvatarViewMode { none, space, show }

class SmsMessageView extends StatefulWidget {
  const SmsMessageView({
    super.key,
    required this.userNumber,
    required this.timeFormat,
    this.message,
    this.outboxMessage,
    this.outboxDeleteEntry,
    this.userReadedUntil,
    this.membersReadedUntil,
    this.avatarViewMode = AvatarViewMode.none,
    this.nameViewMode = NameViewMode.none,
    required this.handleDelete,
    required this.handleRetryFailed,
    required this.handleDiscardFailed,
    this.senderAllowed = true,
    this.handleShare,
    this.handleDiscardUnsent,
    this.handleChangeUnsent,
    this.onRendered,
  });

  final String? userNumber;

  /// The time under each bubble.
  final DateFormat timeFormat;

  final SmsMessage? message;
  final SmsOutboxMessageEntry? outboxMessage;
  final SmsOutboxMessageDeleteEntry? outboxDeleteEntry;

  /// Timestamp of the last message read by the user
  /// Used to display the read status of the message that user didnt see
  final DateTime? userReadedUntil;

  /// Timestamp of the last message read by the members
  /// Used to display the read status of the message sent by the user
  final DateTime? membersReadedUntil;

  /// Controls the visibility of the sender's avatar in the message view
  final AvatarViewMode avatarViewMode;

  /// Controls the visibility of the sender's name in the message view
  final NameViewMode nameViewMode;

  /// Callback function on popup menu delete item selected
  final Function(SmsMessage refMessage) handleDelete;

  /// A send the outbox gave up on, sent again or thrown away from its bubble.
  final Function(SmsOutboxFailure failure) handleRetryFailed;
  final Function(SmsOutboxFailure failure) handleDiscardFailed;

  /// Whether the user's number of the thread may send texts. Where it may not,
  /// the thread takes no reply, and a send that failed is not offered again:
  /// the core would refuse it. It can still be deleted, and a failed delete
  /// retried, which sends no text.
  final bool senderAllowed;

  /// Hands the files of a message to another app.
  final Function(SmsMessage message)? handleShare;

  /// Throws away a message not sent yet whose files are still on their way.
  final Function(SmsOutboxMessageEntry entry)? handleDiscardUnsent;

  /// Takes a failed message back into the bar it was written in, to be
  /// changed - a file taken off - and sent again.
  final Function(SmsOutboxMessageEntry entry)? handleChangeUnsent;

  /// Callback function that is called when the message is mounted by flutter framework
  /// using [PostFrameCallback] to ensure that the message is rendered before calling the function
  final Function()? onRendered;

  @override
  State<SmsMessageView> createState() => _SmsMessageViewState();
}

class _SmsMessageViewState extends State<SmsMessageView> {
  @override
  void initState() {
    super.initState();
    // Call the onRendered callback after the message is mounted by flutter framework
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onRendered?.call());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final message = widget.message;
    final outboxMessage = widget.outboxMessage;
    final outboxDeleteEntry = widget.outboxDeleteEntry;
    final userReadedUntil = widget.userReadedUntil;
    final membersReadedUntil = widget.membersReadedUntil;

    final content = outboxMessage?.content ?? message?.content ?? '';
    final hasContent = (content.isNotEmpty == true) && content != '-';

    final senderNumber = message?.fromPhoneNumber ?? widget.userNumber;
    final isMine = senderNumber == widget.userNumber;
    final isSended = message != null;
    // A failed delete did not happen: the server and the other side still
    // have the message, so the bubble keeps its text and says the delete failed.
    final isDeleted = (outboxDeleteEntry != null && !outboxDeleteEntry.isFailed) || message?.deletedAt != null;
    final failure = SmsOutboxFailure.of(message: outboxMessage, delete: outboxDeleteEntry);
    // A refusal of the message itself can say why, and one a retry would only
    // repeat offers no Retry, as for group messages.
    final failureCode = failure is SmsOutboxMessageFailure ? outboxMessage?.failureCode : null;
    final canRetry =
        OutboxAttempts.canRetry(failureCode) && (failure is! SmsOutboxMessageFailure || widget.senderAllowed);
    // Where the user's own message stands: the server's word once it has it,
    // the outbox's before.
    final sendingStatus = isMine ? message?.sendingStatus ?? outboxMessage?.sendingStatus : null;
    final sendingFailure = message != null ? message.sendingFailure : outboxMessage?.sendingFailure;
    final undelivered = sendingStatus == SendingStatus.notDelivered;

    // A failed message stands among the stored ones at the time it was sent,
    // so it says that time; one on its way is the newest and says none yet.
    final time = message?.createdAt ?? (failure is SmsOutboxMessageFailure ? outboxMessage?.createdAt : null);

    // The files of the bubble: of the stored message, or, while it is on its
    // way, of its outbox entry, with how far each has come.
    final attachments = isDeleted ? const <MessageAttachment>[] : message?.attachments ?? const [];
    final outboxFiles = message == null
        ? outboxMessage?.attachments ?? const <OutboxAttachment>[]
        : const <OutboxAttachment>[];
    final discardUnsent = widget.handleDiscardUnsent;
    final changeUnsent = widget.handleChangeUnsent;
    final share = widget.handleShare;

    var isViewedByMembers = false;
    var isViewedByUser = false;

    if (isSended && membersReadedUntil != null) isViewedByMembers = !message.createdAt.isAfter(membersReadedUntil);
    if (isSended && userReadedUntil != null) isViewedByUser = !message.createdAt.isAfter(userReadedUntil);

    final playFadeForNewMessage = isSended && !isViewedByUser && !isViewedByMembers;

    final popupItems = [
      if (hasContent)
        PopupMenuItem(
          onTap: () => Clipboard.setData(ClipboardData(text: content)),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_textcopy),
            leading: const Icon(Icons.copy_rounded),
            dense: true,
          ),
        ),
      if (isSended && attachments.any((a) => a.status == AttachmentStatus.ready) && share != null)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuShareId,
          onTap: () => share(message),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_share),
            leading: const Icon(Icons.share_outlined),
            dense: true,
          ),
        ),
      // A failed message goes back into the bar as it was written: the one
      // change an SMS has, and only of a message that was not sent. Not where
      // the number may not send at all: sending it again would be refused.
      if (failure is SmsOutboxMessageFailure && widget.senderAllowed && changeUnsent != null)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuEditId,
          onTap: () => changeUnsent(failure.entry),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_edit),
            leading: const Icon(Icons.edit_note_outlined),
            dense: true,
          ),
        ),
      if (failure != null && canRetry)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuRetryId,
          onTap: () => widget.handleRetryFailed(failure),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_retry),
            leading: const Icon(Icons.refresh),
            dense: true,
          ),
        ),
      if (failure != null)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuDiscardId,
          onTap: () => widget.handleDiscardFailed(failure),
          child: ListTile(
            // An unsent message is deleted; a failed delete is only dropped,
            // and the message stays as the server has it.
            title: Text(
              failure is SmsOutboxMessageFailure
                  ? context.l10n.messaging_MessageView_delete
                  : context.l10n.messaging_MessageView_discard,
            ),
            leading: const Icon(Icons.close),
            dense: true,
          ),
        ),
      // A message with files is a while on its way, and can be thrown away
      // at any moment of it: its files stop where they are.
      if (failure == null && outboxMessage != null && outboxFiles.isNotEmpty && discardUnsent != null)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuDiscardId,
          onTap: () => discardUnsent(outboxMessage),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_delete),
            leading: const Icon(Icons.close),
            dense: true,
          ),
        ),
      // A failed delete is sent again with Retry.
      if (isMine && isSended && !isDeleted && outboxDeleteEntry == null)
        PopupMenuItem(
          onTap: () => widget.handleDelete(message),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_delete),
            leading: const Icon(Icons.remove),
            dense: true,
          ),
        ),
    ];

    return MessageBubble(
      isMine: isMine,
      decoration: theme.messageDecoration(isMine, isViewedByUser),
      padding: const EdgeInsets.all(12),
      actions: popupItems,
      // A failed bubble says so, and a tap is the first thing tried on it.
      openOnTap: failure != null,
      fadeIn: playFadeForNewMessage,
      leading: isMine
          ? null
          : switch (widget.avatarViewMode) {
              AvatarViewMode.show => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: LeadingAvatar(username: senderNumber?.substring(senderNumber.length - 2) ?? '', radius: 20),
              ),
              AvatarViewMode.space => const SizedBox(width: 48),
              AvatarViewMode.none => null,
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The user knows their own number: only the other side's heads a run.
          if (widget.nameViewMode == NameViewMode.show && !isMine) ...[
            Text(senderNumber ?? '', style: theme.userNameStyle),
            const SizedBox(height: 4),
          ],
          if (attachments.isNotEmpty) ...[
            MessageAttachmentsView(
              attachments: attachments,
              onOpenMedia: (opened) => AttachmentViewer.show(context, attachments, opened),
              conversation: ConversationKind.sms,
              sentAt: message?.createdAt,
            ),
            if (hasContent) const SizedBox(height: 4),
          ],
          if (outboxFiles.isNotEmpty) ...[
            OutboxAttachmentsView(files: outboxFiles),
            if (hasContent) const SizedBox(height: 4),
          ],
          // A message of files alone has no text to show.
          if (!isDeleted && (hasContent || (attachments.isEmpty && outboxFiles.isEmpty))) ...[
            MessageBody(text: content, isMine: isMine, style: theme.contentStyle),
          ],
          if (isDeleted) ...[Text(context.l10n.messaging_MessageView_deleted, style: theme.subContentStyle)],
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // A failed delete is about deleting, not about where the message went.
              if (failure is SmsOutboxDeleteFailure) ...[
                MessageStateMark(
                  identifier: chatMessageStateFailedId,
                  child: Icon(Icons.error_outline, color: colorScheme.error, size: 12),
                ),
                const SizedBox(width: 2),
                Text(failure.nameL10n(context), style: theme.subContentStyle.copyWith(color: colorScheme.error)),
                const SizedBox(width: 4),
              ] else if (sendingStatus != null)
                MessageSendingMark(status: sendingStatus),
              // Read ticks are for a message that got there.
              if (isMine && isSended && !undelivered && !isViewedByMembers)
                Icon(Icons.done, color: colorScheme.tertiary, size: 12),
              if (isMine && !undelivered && isViewedByMembers)
                Icon(Icons.done_all, color: colorScheme.tertiary, size: 12),
              const SizedBox(width: 2),
              if (time != null) Text(widget.timeFormat.format(time.toLocal()), style: theme.subContentStyle),
            ],
          ),
          if (isMine) MessageSendingReason(failure: sendingFailure, kind: ConversationKind.sms),
        ],
      ),
    );
  }
}
