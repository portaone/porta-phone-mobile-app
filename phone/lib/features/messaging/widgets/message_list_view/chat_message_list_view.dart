import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:auto_route/auto_route.dart';
import 'package:intl/intl.dart';

import 'package:webtrit_phone/app/router/app_router.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/app_localizations.g.mapper.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';
import 'package:webtrit_phone/app/constants.dart';

import 'compose_bar.dart';
import 'compose_controller.dart';
import 'conversation_layout.dart';
import 'exchange_bar.dart';
import 'typing_indicator.dart';
import '../message_view/chat_message_view.dart';

class ChatMessageListView extends StatefulWidget {
  const ChatMessageListView({
    required this.userId,
    required this.isGroup,
    required this.messages,
    required this.fetchingHistory,
    required this.outboxMessages,
    required this.outboxMessageEdits,
    required this.outboxMessageDeletes,
    required this.readCursors,
    required this.historyEndReached,
    required this.onSendMessage,
    required this.onSendReply,
    required this.onSendForward,
    required this.onSendEdit,
    required this.onDelete,
    required this.onRetryFailed,
    required this.onDiscardFailed,
    required this.userReadedUntilUpdate,
    required this.onFetchHistory,
    this.onDiscardUnsent,
    this.onResendChanged,
    this.attachments,
    this.onNotify,
    super.key,
  });

  final String userId;
  final bool isGroup;
  final List<ChatMessage> messages;
  final List<ChatOutboxMessageEntry> outboxMessages;
  final List<ChatOutboxMessageEditEntry> outboxMessageEdits;
  final List<ChatOutboxMessageDeleteEntry> outboxMessageDeletes;
  final List<ChatMessageReadCursor> readCursors;
  final bool fetchingHistory;
  final bool historyEndReached;
  final Function(String content, List<ComposeAttachment> files) onSendMessage;
  final Function(String content, ChatMessage refMessage, List<ComposeAttachment> files) onSendReply;
  final Function(String content, ChatMessage refMessage) onSendForward;
  final Function(String content, ChatMessage refMessage) onSendEdit;
  final Function(ChatMessage refMessage) onDelete;
  final Function(ChatOutboxFailure failure) onRetryFailed;
  final Function(ChatOutboxFailure failure) onDiscardFailed;
  final Function(DateTime until) userReadedUntilUpdate;
  final Future Function() onFetchHistory;

  /// Throws away a message not sent yet whose files are still on their way.
  final Function(ChatOutboxMessageEntry entry)? onDiscardUnsent;

  /// Sends a failed message again as the user changed it: with this text and
  /// these files, which are those it kept and files picked since.
  final Function(ChatOutboxMessageEntry entry, String content, List<ComposeAttachment> files)? onResendChanged;

  /// What a message of this chat may carry and its limits; null when it
  /// carries no files, and the attach control is then not there.
  final AttachmentsInfo? attachments;

  /// Says to the user why picked files were not taken.
  final ValueChanged<MessagingNotification>? onNotify;

  @override
  State<ChatMessageListView> createState() => _ChatMessageListViewState();
}

class _ChatMessageListViewState extends State<ChatMessageListView> {
  late final chatsForwardingCubit = context.read<ChatsForwardingCubit>();
  late final compose = ComposeController();
  late final scrollController = ScrollController();

  List<_ChatMessageListViewEntry> viewEntries = [];
  DateTime? computeTime;

  /// The message the text will replace the content of, and the one it will
  /// answer: only a chat has them, so they are this view's and not the bar's.
  ChatMessage? editingMessage;
  ChatMessage? replyingMessage;

  /// The failed message of the user's own that is back in the bar, as it was
  /// when it was written, to be changed and sent again.
  ChatOutboxMessageEntry? changingUnsent;

  bool scrolledAway = false;

  @override
  void initState() {
    super.initState();
    scrollController.addListener(() {
      final maxScroll = scrollController.position.maxScrollExtent;
      final position = scrollController.position.pixels;
      final scrollRemaining = maxScroll - position;

      const hystoryFetchScrollThreshold = 500.0;
      final shouldFetch = scrollRemaining < hystoryFetchScrollThreshold;
      final canFetch = !widget.historyEndReached && !widget.fetchingHistory;
      if (shouldFetch && canFetch) widget.onFetchHistory();

      const scrolledThreshold = 1000;
      final scrolledAway = position > scrolledThreshold;
      if (this.scrolledAway != scrolledAway) setState(() => this.scrolledAway = scrolledAway);
    });
    computeViewEntries();
  }

  @override
  void dispose() {
    scrollController.dispose();
    compose.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChatMessageListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    computeViewEntries();
  }

  Future<void> computeViewEntries() async {
    _ComputeParams params = (
      userId: widget.userId,
      messages: widget.messages,
      outboxMessages: widget.outboxMessages,
      outboxMessageEdits: widget.outboxMessageEdits,
      outboxMessageDeletes: widget.outboxMessageDeletes,
      readCursors: widget.readCursors,
      dueTime: DateTime.now(),
    );

    final result = await compute(_computeList, params);
    if (!mounted) return;
    if (computeTime != null && result.dueTime.isBefore(computeTime!)) return;
    setState(() {
      viewEntries = result.entries;
      computeTime = result.dueTime;
    });
  }

  void scrollToBottom() {
    scrollController.animateTo(0, duration: const Duration(milliseconds: 600), curve: Curves.easeInOutExpo);
  }

  void handleSend() {
    final messageForForward = chatsForwardingCubit.state;
    final content = compose.content;
    final replyingTo = replyingMessage;
    final editing = editingMessage;
    final changing = changingUnsent;

    if (changing != null) {
      if (!compose.hasSomething) return;
      widget.onResendChanged?.call(changing, content ?? '', compose.takeAttachments());
      setState(() => changingUnsent = null);
    } else if (messageForForward != null) {
      if (content == null) return;
      widget.onSendForward(content, messageForForward);
      chatsForwardingCubit.clear();
    } else if (editing != null) {
      if (content == null) return;
      widget.onSendEdit(content, editing);
      setState(() => editingMessage = null);
    } else {
      // A message of its own, or an answer: either goes with a text, with
      // files, or with both.
      if (!compose.hasSomething) return;
      final files = compose.takeAttachments();
      if (replyingTo != null) {
        widget.onSendReply(content ?? '', replyingTo, files);
        setState(() => replyingMessage = null);
      } else {
        widget.onSendMessage(content ?? '', files);
      }
    }

    compose.clearText();
    scrollToBottom();
  }

  void handleSetForReply(ChatMessage message) {
    chatsForwardingCubit.clear();
    stopChangingUnsent();
    setState(() {
      editingMessage = null;
      replyingMessage = message;
    });
  }

  /// Puts the failed message [entry] back into the bar as it was when it was
  /// written: its text in the field and its files above it, each with the
  /// control that takes it off, the one it failed for marked. Sending then
  /// sends that message again as changed; cancelling leaves it as it was.
  void handleSetForChangeUnsent(ChatOutboxMessageEntry entry) {
    chatsForwardingCubit.clear();
    final storage = context.read<AttachmentsOutboxRepository>();
    final files = [
      for (final file in entry.attachments)
        if (file.sourcePath case final sourcePath?)
          ComposeAttachment.stored(file, sourcePath, storage.file(sourcePath)),
    ];
    removePicked(compose.replaceAttachments(files));
    setState(() {
      editingMessage = null;
      replyingMessage = null;
      changingUnsent = entry;
    });
    compose.input.text = entry.content;
  }

  /// Leaves the failed message being changed as it was, and the bar empty.
  void stopChangingUnsent() {
    if (changingUnsent == null) return;
    removePicked(compose.replaceAttachments(const []));
    compose.clearText();
    setState(() => changingUnsent = null);
  }

  /// Hands the files of [message] to another app through the share sheet,
  /// downloading those not on the device yet.
  Future<void> handleShare(ChatMessage message) async {
    final cache = context.read<AttachmentsRepository>();
    final actions = context.read<AttachmentActions>();
    try {
      final files = [
        for (final attachment in message.attachments)
          if (attachment.status == AttachmentStatus.ready) (await cache.fetchFile(attachment.id), attachment),
      ];
      if (files.isNotEmpty) await actions.shareAll(files);
    } catch (_) {
      widget.onNotify?.call(const AttachmentDownloadFailedNotification());
    }
  }

  /// Removes from the device those of [files] that are no message's: picked
  /// and not sent. A file of a failed message is its row's.
  void removePicked(List<ComposeAttachment> files) {
    final storage = context.read<AttachmentsOutboxRepository>();
    for (final file in files) {
      if (!file.stored) storage.removeFiles(file.id);
    }
  }

  void handleSetForForward(ChatMessage message) async {
    stopChangingUnsent();
    setState(() {
      editingMessage = null;
      replyingMessage = null;
    });
    final cubitRef = chatsForwardingCubit;
    context.router.navigate(const MainScreenPageRoute(children: [ConversationsScreenPageRoute()]));
    await Future.delayed(const Duration(milliseconds: 300));
    cubitRef.setForForward(message);
  }

  void handleSetForEdit(ChatMessage message) {
    chatsForwardingCubit.clear();
    stopChangingUnsent();
    setState(() {
      replyingMessage = null;
      editingMessage = message;
    });
    compose.input.text = message.content;
  }

  void handleDelete(ChatMessage message) {
    widget.onDelete(message);
  }

  String formatChatMessageDate(
    DateTime messageDate, {
    required DateFormat weekday,
    required DateFormat weekdayDayMonth,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(messageDate.year, messageDate.month, messageDate.day);

    final difference = today.difference(date).inDays;

    if (difference == 0) return context.l10n.messaging_MessageView_today;
    if (difference == 1) return context.l10n.messaging_MessageView_yesterday;
    if (difference < 7) return weekday.format(messageDate.toLocal());

    return weekdayDayMonth.format(messageDate.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    return ConversationLayout(list: list(), bar: field(), scrolledAway: scrolledAway, onScrollToBottom: scrollToBottom);
  }

  Widget list() {
    final appTime = context.read<AppTime>();
    final locale = Localizations.localeOf(context);
    final timeFormat = appTime.hourMinuteFormat(locale);
    final weekdayFormat = appTime.weekdayFormat(locale);
    final weekdayDayMonthFormat = appTime.weekdayDayMonthFormat(locale);
    return GestureDetector(
      // A tap anywhere puts the keyboard away. It is a convenience for a
      // finger and nothing a screen reader should be taken to - left in the
      // tree it turns the whole screen into one nameless stop.
      excludeFromSemantics: true,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ListView(
        controller: scrollController,
        reverse: true,
        // TODO: migrate to scrollCacheExtent (deprecated after Flutter 3.41.0-0.0.pre)
        // ignore: deprecated_member_use
        cacheExtent: 500,
        // No padding of its own: a list without one keeps clear of what its
        // MediaQuery says is covered, and ConversationLayout puts the app bar
        // and the bar a message is written in there, at the height each has.
        children: [
          TypingIndicator(userId: widget.userId, typingUsers: context.watch<ChatTypingCubit>().state),
          ...viewEntries.map((entry) {
            if (entry is _MessageViewEntry) {
              return SizedBox(
                key: Key(entry.message?.idKey ?? entry.outboxMessage!.idKey),
                child: ChatMessageView(
                  userId: widget.userId,
                  timeFormat: timeFormat,
                  message: entry.message,
                  outboxMessage: entry.outboxMessage,
                  outboxEditEntry: entry.outboxEditEntry,
                  outboxDeleteEntry: entry.outboxDeleteEntry,
                  userReadedUntil: entry.userReadedUntil,
                  membersReadedUntil: entry.membersReadedUntil,
                  avatarViewMode: widget.isGroup
                      ? (entry.lastInSequence == true)
                            ? AvatarViewMode.show
                            : AvatarViewMode.space
                      : AvatarViewMode.none,
                  nameViewMode: (widget.isGroup && entry.firstInSequence == true)
                      ? NameViewMode.show
                      : NameViewMode.none,
                  handleSetForReply: handleSetForReply,
                  handleSetForForward: handleSetForForward,
                  handleSetForEdit: handleSetForEdit,
                  handleDelete: handleDelete,
                  handleRetryFailed: widget.onRetryFailed,
                  handleDiscardFailed: widget.onDiscardFailed,
                  handleShare: handleShare,
                  handleDiscardUnsent: widget.onDiscardUnsent,
                  handleChangeUnsent: widget.onResendChanged != null ? handleSetForChangeUnsent : null,
                  onRendered: () {
                    final message = entry.message;
                    if (message == null) return;

                    final mine = message.senderId == widget.userId;
                    if (mine) return;

                    final userReadedUntil = widget.readCursors.userReadedUntil(widget.userId);
                    final reachedUnreaded = userReadedUntil == null || message.createdAt.isAfter(userReadedUntil);
                    if (reachedUnreaded) widget.userReadedUntilUpdate(message.createdAt);
                  },
                ),
              );
            }

            if (entry is _DateViewEntry) {
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: Text(
                    formatChatMessageDate(entry.date, weekday: weekdayFormat, weekdayDayMonth: weekdayDayMonthFormat),
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              );
            }

            return const SizedBox();
          }),
          HistoryFetchIndicator(widget.fetchingHistory),
          // The oldest message does not touch the app bar.
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget field() {
    return BlocBuilder<ChatsForwardingCubit, ChatMessage?>(
      builder: (context, messageForForward) {
        return ComposeBar(
          compose: compose,
          onSend: handleSend,
          onChanged: (value) => context.read<ChatTypingCubit>().sendTyping(),
          maxLength: kAppMessagingMaxLength,
          exchange: exchange(messageForForward),
          showField: messageForForward == null,
          // Files go with a message of its own or with an answer; a change
          // of a sent message changes its text alone.
          attachments: editingMessage == null ? widget.attachments : null,
          onSendVoice: (voice) {
            widget.onSendMessage('', [voice]);
            scrollToBottom();
          },
          onNotify: widget.onNotify,
        );
      },
    );
  }

  /// The bar above the field: a change of a message before an answer to one,
  /// and either before a message being passed on, as they were told apart
  /// before the three had one bar.
  Widget? exchange(ChatMessage? messageForForward) {
    final changing = changingUnsent;
    if (changing != null) {
      return ExchangeBar(
        kind: ExchangeKind.edit,
        text: changing.attachments.textOr(context.l10n, changing.content),
        onCancel: () {
          stopChangingUnsent();
          FocusScope.of(context).unfocus();
        },
      );
    }

    final editing = editingMessage;
    if (editing != null) {
      return ExchangeBar(
        kind: ExchangeKind.edit,
        text: editing.content,
        onCancel: () {
          setState(() => editingMessage = null);
          compose.clearText();
          FocusScope.of(context).unfocus();
        },
      );
    }

    final replyingTo = replyingMessage;
    if (replyingTo != null) {
      return ExchangeBar(
        kind: ExchangeKind.reply,
        text: replyingTo.attachments.textOr(context.l10n, replyingTo.content),
        onCancel: () {
          setState(() => replyingMessage = null);
          FocusScope.of(context).unfocus();
        },
      );
    }

    if (messageForForward != null) {
      return ExchangeBar(
        kind: ExchangeKind.forward,
        text: messageForForward.attachments.textOr(context.l10n, messageForForward.content),
        onCancel: chatsForwardingCubit.clear,
        onConfirm: () {
          widget.onSendForward(messageForForward.content, messageForForward);
          chatsForwardingCubit.clear();
        },
      );
    }

    return null;
  }
}

sealed class _ChatMessageListViewEntry {}

final class _MessageViewEntry extends _ChatMessageListViewEntry {
  final ChatMessage? message;
  final ChatOutboxMessageEntry? outboxMessage;
  final ChatOutboxMessageEditEntry? outboxEditEntry;
  final ChatOutboxMessageDeleteEntry? outboxDeleteEntry;
  final DateTime? userReadedUntil;
  final DateTime? membersReadedUntil;
  final bool? lastInSequence;
  final bool? firstInSequence;

  _MessageViewEntry({
    this.message,
    this.outboxMessage,
    this.outboxEditEntry,
    this.outboxDeleteEntry,
    this.userReadedUntil,
    this.membersReadedUntil,
    this.lastInSequence,
    this.firstInSequence,
  });
}

final class _DateViewEntry extends _ChatMessageListViewEntry {
  final DateTime date;

  _DateViewEntry(this.date);
}

typedef _ComputeParams = ({
  String userId,
  List<ChatMessage> messages,
  List<ChatOutboxMessageEntry> outboxMessages,
  List<ChatOutboxMessageEditEntry> outboxMessageEdits,
  List<ChatOutboxMessageDeleteEntry> outboxMessageDeletes,
  List<ChatMessageReadCursor> readCursors,
  DateTime dueTime,
});

typedef _ComputeResult = ({List<_ChatMessageListViewEntry> entries, DateTime dueTime});

_ComputeResult _computeList(_ComputeParams params) {
  final userId = params.userId;
  final messages = params.messages;
  final outboxMessages = params.outboxMessages;
  final outboxMessageEdits = params.outboxMessageEdits;
  final outboxMessageDeletes = params.outboxMessageDeletes;
  final readCursors = params.readCursors;
  final dueTime = params.dueTime;

  final userReadedUntil = readCursors.userReadedUntil(userId);
  final membersReadedUntil = readCursors.participantsReadedUntil(userId);

  final entries = <_ChatMessageListViewEntry>[];

  final thread = OutboxThread.of(messages: messages, outbox: outboxMessages);
  for (final entry in thread.sending) {
    entries.add(_MessageViewEntry(outboxMessage: entry));
  }

  final rows = thread.rows;
  for (var i = 0; i <= rows.length - 1; i++) {
    final row = rows[i];
    final message = row.message;
    final editEntry = message == null
        ? null
        : outboxMessageEdits.firstWhereOrNull((element) => element.idKey == message.idKey);
    final deleteEntry = message == null
        ? null
        : outboxMessageDeletes.firstWhereOrNull((element) => element.idKey == message.idKey);

    final isLast = i == 0;
    final nextRow = isLast ? null : rows[i - 1];

    var lastMsgOfTheDay = false;
    var firstMsgOfTheDay = false;

    if (nextRow != null) {
      lastMsgOfTheDay = !nextRow.time.isSameDay(row.time);
    }

    if (i == rows.length - 1) {
      firstMsgOfTheDay = true;
    } else {
      firstMsgOfTheDay = !rows[i + 1].time.isSameDay(row.time);
    }

    final lastInSequence = isLast || nextRow!.senderId(userId) != row.senderId(userId) || lastMsgOfTheDay;

    final firstInSequence =
        i == rows.length - 1 || rows[i + 1].senderId(userId) != row.senderId(userId) || firstMsgOfTheDay;

    entries.add(
      _MessageViewEntry(
        message: message,
        outboxMessage: row.outbox,
        outboxEditEntry: editEntry,
        outboxDeleteEntry: deleteEntry,
        userReadedUntil: userReadedUntil,
        membersReadedUntil: membersReadedUntil,
        lastInSequence: lastInSequence,
        firstInSequence: firstInSequence,
      ),
    );

    if (firstMsgOfTheDay) {
      entries.add(_DateViewEntry(row.time));
    }
  }

  return (entries: entries, dueTime: dueTime);
}
