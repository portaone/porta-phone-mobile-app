import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'message_body.dart';
import 'message_bubble.dart';

import 'package:webtrit_phone/features/messaging/widgets/message_view/message_state_mark.dart';

enum AvatarViewMode { none, space, show }

enum NameViewMode { none, show }

class ChatMessageView extends StatefulWidget {
  const ChatMessageView({
    super.key,
    required this.userId,
    required this.timeFormat,
    this.message,
    this.outboxMessage,
    this.outboxEditEntry,
    this.outboxDeleteEntry,
    this.userReadedUntil,
    this.membersReadedUntil,
    this.avatarViewMode = AvatarViewMode.none,
    this.nameViewMode = NameViewMode.none,
    required this.handleSetForReply,
    required this.handleSetForForward,
    required this.handleSetForEdit,
    required this.handleDelete,
    required this.handleRetryFailed,
    required this.handleDiscardFailed,
    this.handleShare,
    this.handleDiscardUnsent,
    this.handleChangeUnsent,
    this.onRendered,
  });

  final String userId;

  /// The time under each bubble.
  final DateFormat timeFormat;

  final ChatMessage? message;
  final ChatOutboxMessageEntry? outboxMessage;
  final ChatOutboxMessageEditEntry? outboxEditEntry;
  final ChatOutboxMessageDeleteEntry? outboxDeleteEntry;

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

  /// Callback function on popup menu reply item selected
  final Function(ChatMessage refMessage) handleSetForReply;

  /// Callback function on popup menu forward item selected
  final Function(ChatMessage refMessage) handleSetForForward;

  /// Callback function on popup menu edit item selected
  final Function(ChatMessage refMessage) handleSetForEdit;

  /// Callback function on popup menu delete item selected
  final Function(ChatMessage refMessage) handleDelete;

  /// Sends a failed message, edit or delete again.
  final Function(ChatOutboxFailure failure) handleRetryFailed;

  /// Throws a failed message, edit or delete away.
  final Function(ChatOutboxFailure failure) handleDiscardFailed;

  /// Throws away a message not sent yet whose files are still on their way.
  final Function(ChatOutboxMessageEntry entry)? handleDiscardUnsent;

  /// Hands the files of a message to another app.
  final Function(ChatMessage message)? handleShare;

  /// Takes a failed message back into the bar it was written in, to be
  /// changed - a file taken off - and sent again.
  final Function(ChatOutboxMessageEntry entry)? handleChangeUnsent;

  /// Callback function that is called when the message is mounted by flutter framework
  /// using [PostFrameCallback] to ensure that the message is rendered before calling the function
  final Function()? onRendered;

  @override
  State<ChatMessageView> createState() => _ChatMessageViewState();
}

class _ChatMessageViewState extends State<ChatMessageView> {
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
    final outboxEditEntry = widget.outboxEditEntry;
    final outboxDeleteEntry = widget.outboxDeleteEntry;
    final userReadedUntil = widget.userReadedUntil;
    final membersReadedUntil = widget.membersReadedUntil;

    final content = outboxEditEntry?.newContent ?? outboxMessage?.content ?? message?.content ?? '';
    final hasContent = (content.isNotEmpty == true) && content != '-';

    final senderId = message?.senderId ?? widget.userId;
    final isMine = senderId == widget.userId;
    final isSended = message != null;
    final isEdited = outboxEditEntry != null || message?.editedAt != null;
    // A failed delete did not happen: the server and the other side still
    // have the message, so the bubble keeps its text and says the delete failed.
    final isDeleted = (outboxDeleteEntry != null && !outboxDeleteEntry.isFailed) || message?.deletedAt != null;

    // An edit of a deleted message is over, failed or not: nothing is left to
    // edit, and sending it again would write the text back on the server.
    final failure = ChatOutboxFailure.of(
      message: outboxMessage,
      edit: isDeleted ? null : outboxEditEntry,
      delete: outboxDeleteEntry,
    );
    // A refusal of the message itself can say why, and one a retry would only
    // repeat offers no Retry, as for group messages.
    final failureCode = failure is ChatOutboxMessageFailure ? outboxMessage?.failureCode : null;
    final canRetry = OutboxAttempts.canRetry(failureCode);
    // A chat message on the server has no further status of its own: its
    // read marks say the rest. Before that, the outbox says where it stands.
    final sendingStatus = isMine && !isSended ? outboxMessage?.sendingStatus ?? SendingStatus.pending : null;

    // A failed message stands among the stored ones at the time it was sent,
    // so it says that time; one on its way is the newest and says none yet.
    final time = message?.createdAt ?? (failure is ChatOutboxMessageFailure ? outboxMessage?.createdAt : null);

    // The files of the bubble: of the stored message, or, while it is on its
    // way, of its outbox entry, with how far each has come.
    final attachments = isDeleted ? const <MessageAttachment>[] : message?.attachments ?? const [];
    final outboxFiles = message == null
        ? outboxMessage?.attachments ?? const <OutboxAttachment>[]
        : const <OutboxAttachment>[];
    final discardUnsent = widget.handleDiscardUnsent;
    final changeUnsent = widget.handleChangeUnsent;
    final share = widget.handleShare;

    final isForward = message?.forwardFromId != null && message?.authorId != null;
    final isReply = message?.replyToId != null;

    var isViewedByMembers = false;
    var isViewedByUser = false;

    if (isSended && membersReadedUntil != null) isViewedByMembers = !message.createdAt.isAfter(membersReadedUntil);
    if (isSended && userReadedUntil != null) isViewedByUser = !message.createdAt.isAfter(userReadedUntil);

    final playFadeForNewMessage = isSended && !isViewedByUser && !isViewedByMembers;

    final popupItems = [
      if (hasContent)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuCopyId,
          // The text on the bubble: an unsent message has no stored one yet.
          onTap: () => Clipboard.setData(ClipboardData(text: content)),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_textcopy),
            leading: const Icon(Icons.copy_rounded),
            dense: true,
          ),
        ),
      if (isSended && !isDeleted)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuReplyId,
          onTap: () => widget.handleSetForReply(message),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_reply),
            leading: const Icon(Icons.question_answer_outlined),
            dense: true,
          ),
        ),
      if (isSended && !isDeleted)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuForwardId,
          onTap: () => widget.handleSetForForward(message),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_forward),
            leading: const Icon(Icons.forward_outlined),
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
      if (isMine && isSended && !isForward && !isDeleted)
        MessagingPopupMenuItem(
          identifier: chatMessageMenuEditId,
          onTap: () => widget.handleSetForEdit(message),
          child: ListTile(
            title: Text(context.l10n.messaging_MessageView_edit),
            leading: const Icon(Icons.edit_note_outlined),
            dense: true,
          ),
        ),
      // A failed message of the user's own goes back into the bar as it was
      // written; one passed on has nothing of the user's to change.
      if (failure is ChatOutboxMessageFailure && failure.entry.forwardFromId == null && changeUnsent != null)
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
            // An unsent message is deleted; a failed edit or delete is only
            // dropped, and the message stays as the server has it.
            title: Text(
              failure is ChatOutboxMessageFailure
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
        MessagingPopupMenuItem(
          identifier: chatMessageMenuDeleteId,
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
      padding: const EdgeInsets.all(8),
      actions: popupItems,
      // A failed bubble says so, and a tap is the first thing tried on it.
      openOnTap: failure != null,
      fadeIn: playFadeForNewMessage,
      leading: isMine
          ? null
          : switch (widget.avatarViewMode) {
              AvatarViewMode.show => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ContactInfoBuilder(
                  source: ContactSourceId(ContactSourceType.external, senderId),
                  builder: (context, contact) {
                    return LeadingAvatar(
                      username: contact?.displayTitle,
                      thumbnail: contact?.thumbnail,
                      thumbnailUrl: contact?.thumbnailUrl,
                      radius: 20,
                      badge: AvatarStatusBadge.maybe(
                        registered: contact?.registered,
                        presenceInfo: contact?.presenceInfo,
                      ),
                    );
                  },
                ),
              ),
              AvatarViewMode.space => const SizedBox(width: 48),
              AvatarViewMode.none => null,
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.nameViewMode == NameViewMode.show) ...[
            ParticipantName(senderId: senderId, userId: widget.userId, key: Key(senderId), style: theme.userNameStyle),
            const SizedBox(height: 4),
          ],
          if (isReply) ...[
            ReplyQuote(userId: widget.userId, message: message!, isMine: isMine),
            const SizedBox(height: 4),
          ],
          if (isForward) ...[ForwartQuote(context: context, userId: widget.userId, msg: message!, isMine: isMine)],
          if (attachments.isNotEmpty) ...[
            MessageAttachmentsView(
              attachments: attachments,
              onOpenMedia: (opened) => AttachmentViewer.show(context, attachments, opened),
              conversation: ConversationKind.chat,
              sentAt: message?.createdAt,
            ),
            if (hasContent) const SizedBox(height: 4),
          ],
          if (outboxFiles.isNotEmpty) ...[
            OutboxAttachmentsView(files: outboxFiles),
            if (hasContent) const SizedBox(height: 4),
          ],
          // A message of files alone has no text to show.
          if (!isForward && !isDeleted && (hasContent || (attachments.isEmpty && outboxFiles.isEmpty))) ...[
            MessageBody(text: content, isMine: isMine, style: theme.contentStyle),
          ],
          if (isEdited && !isDeleted) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text(context.l10n.messaging_MessageView_edited, style: theme.subContentStyle),
            ),
          ],
          if (isDeleted) ...[Text(context.l10n.messaging_MessageView_deleted, style: theme.subContentStyle)],
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // A failed edit or delete is about that action, not about where
              // the message went.
              if (failure != null && failure is! ChatOutboxMessageFailure) ...[
                MessageStateMark(
                  identifier: chatMessageStateFailedId,
                  child: Icon(Icons.error_outline, color: colorScheme.error, size: 12),
                ),
                const SizedBox(width: 2),
                Text(failure.nameL10n(context), style: theme.subContentStyle.copyWith(color: colorScheme.error)),
                const SizedBox(width: 4),
              ] else if (sendingStatus != null)
                MessageSendingMark(status: sendingStatus),
              if (isMine && isSended && !isViewedByMembers)
                MessageStateMark(
                  identifier: chatMessageStateSentId,
                  child: Icon(Icons.done, color: colorScheme.tertiary, size: 12),
                ),
              if (isMine && isViewedByMembers)
                MessageStateMark(
                  identifier: chatMessageStateReadId,
                  child: Icon(Icons.done_all, color: colorScheme.tertiary, size: 12),
                ),
              const SizedBox(width: 2),
              if (time != null) Text(widget.timeFormat.format(time.toLocal()), style: theme.subContentStyle),
            ],
          ),
          if (isMine && !isSended)
            MessageSendingReason(failure: outboxMessage?.sendingFailure, kind: ConversationKind.chat),
        ],
      ),
    );
  }
}

class ReplyQuote extends StatefulWidget {
  const ReplyQuote({super.key, required this.userId, required this.message, required this.isMine});

  final String userId;
  final ChatMessage message;
  final bool isMine;

  @override
  State<ReplyQuote> createState() => _ReplyQuoteState();
}

class _ReplyQuoteState extends State<ReplyQuote> {
  late final chatsRepository = context.read<ChatsRepository>();
  late final client = context.read<MessagingBloc>().state.client;

  /// Fetch the message from local
  /// If the message is not found in the local storage, it will fetch it from the server
  /// and store it in the local storage silently to other components
  /// to avoid inconsistency if message older than the current chat history
  Future<ChatMessage?> fetchMessage(int msgId, int chatId) async {
    final msg = await chatsRepository.getMessageById(msgId);
    if (msg != null) return msg;

    final channel = client.getChatChannel(chatId);
    if (channel == null) return null;

    final message = await channel.getChatMessage(msgId);
    if (message != null) {
      await chatsRepository.upsertMessage(message, silent: true);
      return message;
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return FutureBuilder(
      future: fetchMessage(widget.message.replyToId!, widget.message.chatId),
      builder: (context, snapshot) {
        final message = snapshot.data;

        return Container(
          padding: const EdgeInsets.all(8),
          decoration: theme.roundQuoteDecoration(widget.isMine),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message != null)
                    ParticipantName(
                      senderId: message.senderId,
                      userId: widget.userId,
                      key: Key(message.senderId),
                      style: theme.userNameStyle,
                    )
                  else
                    Text('...', style: theme.userNameStyle),
                  const SizedBox(width: 8),
                  Icon(Icons.reply_outlined, color: theme.contentColor, size: 14),
                ],
              ),
              const SizedBox(height: 4),
              MessageBody(
                // An answered message of files alone is quoted by its files.
                text: message?.attachments.textOr(context.l10n, message.content) ?? '...',
                isMine: widget.isMine,
                style: theme.contentStyle,
              ),
            ],
          ),
        );
      },
    );
  }
}

class ForwartQuote extends StatelessWidget {
  const ForwartQuote({super.key, required this.context, required this.userId, required this.msg, required this.isMine});

  final BuildContext context;
  final String userId;
  final ChatMessage msg;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: theme.roundQuoteDecoration(isMine),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ParticipantName(senderId: msg.authorId!, userId: userId, style: theme.userNameStyle),
              ),
              const SizedBox(width: 8),
              Icon(Icons.forward_outlined, color: theme.contentColor, size: 14),
            ],
          ),
          const SizedBox(height: 4),
          // A message of files alone has no text to quote: its files follow below.
          if (msg.content.isNotEmpty) MessageBody(text: msg.content, isMine: isMine, style: theme.contentStyle),
        ],
      ),
    );
  }
}
