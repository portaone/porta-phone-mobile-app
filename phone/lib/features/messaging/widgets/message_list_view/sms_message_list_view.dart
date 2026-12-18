import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';
import 'package:webtrit_phone/app/constants.dart';

import 'compose_bar.dart';
import 'compose_controller.dart';
import 'conversation_layout.dart';
import 'exchange_bar.dart';
import 'typing_indicator.dart';
import '../message_view/sms_message_view.dart';

class SmsMessageListView extends StatefulWidget {
  const SmsMessageListView({
    required this.userId,
    required this.userNumber,
    required this.senderAllowed,
    required this.messages,
    required this.fetchingHistory,
    required this.outboxMessages,
    required this.outboxMessageDeletes,
    required this.readCursors,
    required this.historyEndReached,
    required this.onSendMessage,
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
  final String? userNumber;

  /// Whether [userNumber] may send texts; false for a toll-free number where
  /// the core does not let such numbers send SMS. The field then gives way to
  /// a notice saying why, as in a group no reply can go to, and a failed send
  /// offers no Retry.
  final bool senderAllowed;
  final List<SmsMessage> messages;
  final List<SmsOutboxMessageEntry> outboxMessages;
  final List<SmsOutboxMessageDeleteEntry> outboxMessageDeletes;
  final List<SmsMessageReadCursor> readCursors;
  final bool fetchingHistory;
  final bool historyEndReached;
  final Function(String content, List<ComposeAttachment> files) onSendMessage;
  final Function(SmsMessage refMessage) onDelete;

  /// A send the outbox gave up on, sent again or thrown away.
  final Function(SmsOutboxFailure failure) onRetryFailed;
  final Function(SmsOutboxFailure failure) onDiscardFailed;
  final Function(DateTime until) userReadedUntilUpdate;
  final Future Function() onFetchHistory;

  /// Throws away a message not sent yet whose files are still on their way.
  final Function(SmsOutboxMessageEntry entry)? onDiscardUnsent;

  /// Sends a failed message again as the user changed it: with this text and
  /// these files, which are those it kept and files picked since. The only
  /// change of a message an SMS has, and only of one not sent.
  final Function(SmsOutboxMessageEntry entry, String content, List<ComposeAttachment> files)? onResendChanged;

  /// What an SMS may carry and its limits; null when it carries no files, and
  /// the attach control is then not there.
  final AttachmentsInfo? attachments;

  /// Says to the user why picked files were not taken.
  final ValueChanged<MessagingNotification>? onNotify;

  @override
  State<SmsMessageListView> createState() => _SmsMessageListViewState();
}

class _SmsMessageListViewState extends State<SmsMessageListView> {
  late final compose = ComposeController();
  late final scrollController = ScrollController();

  List<_SmsMessageListViewEntry> viewEntries = [];
  DateTime? computeTime;

  /// The failed message of the user's own that is back in the bar, as it was
  /// when it was written, to be changed and sent again.
  SmsOutboxMessageEntry? changingUnsent;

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
  void didUpdateWidget(SmsMessageListView oldWidget) {
    super.didUpdateWidget(oldWidget);

    computeViewEntries();
  }

  Future<void> computeViewEntries() async {
    _ComputeParams params = (
      userId: widget.userId,
      userNumber: widget.userNumber,
      messages: widget.messages,
      outboxMessages: widget.outboxMessages,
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
    // A text, files, or both; one message whatever the number of files.
    if (!compose.hasSomething) return;
    final content = compose.content ?? '';
    final changing = changingUnsent;

    if (changing != null) {
      widget.onResendChanged?.call(changing, content, compose.takeAttachments());
      setState(() => changingUnsent = null);
    } else {
      widget.onSendMessage(content, compose.takeAttachments());
    }

    compose.clearText();
    scrollToBottom();
  }

  /// Puts the failed message [entry] back into the bar as it was when it was
  /// written, as the chat's view does: its text in the field and its files
  /// above it, the one it failed for marked.
  void handleSetForChangeUnsent(SmsOutboxMessageEntry entry) {
    final storage = context.read<AttachmentsOutboxRepository>();
    final files = [
      for (final file in entry.attachments)
        if (file.sourcePath case final sourcePath?)
          ComposeAttachment.stored(file, sourcePath, storage.file(sourcePath)),
    ];
    removePicked(compose.replaceAttachments(files));
    setState(() => changingUnsent = entry);
    compose.input.text = entry.content;
  }

  /// Leaves the failed message being changed as it was, and the bar empty.
  void stopChangingUnsent() {
    if (changingUnsent == null) return;
    removePicked(compose.replaceAttachments(const []));
    compose.clearText();
    setState(() => changingUnsent = null);
  }

  /// Removes from the device those of [files] that are no message's: picked
  /// and not sent. A file of a failed message is its row's.
  void removePicked(List<ComposeAttachment> files) {
    final storage = context.read<AttachmentsOutboxRepository>();
    for (final file in files) {
      if (!file.stored) storage.removeFiles(file.id);
    }
  }

  /// Hands the files of [message] to another app through the share sheet,
  /// downloading those not on the device yet.
  Future<void> handleShare(SmsMessage message) async {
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

  void handleDelete(SmsMessage message) {
    widget.onDelete(message);
  }

  @override
  Widget build(BuildContext context) {
    return ConversationLayout(
      list: list(),
      bar: widget.senderAllowed
          ? ComposeBar(
              compose: compose,
              onSend: handleSend,
              onChanged: (value) => context.read<SmsTypingCubit>().sendTyping(),
              maxLength: kSmsMessagingMaxLength,
              exchange: exchange(),
              attachments: widget.attachments,
              onSendVoice: (voice) {
                widget.onSendMessage('', [voice]);
                scrollToBottom();
              },
              onNotify: widget.onNotify,
              contactExtensions: false,
            )
          : ConversationReadOnlyNotice(
              text: context.l10n.messaging_MessageListView_smsTollFree,
              identifier: smsReadOnlyNoticeId,
            ),
      scrolledAway: scrolledAway,
      onScrollToBottom: scrollToBottom,
    );
  }

  /// The bar above the field while a failed message is being changed.
  Widget? exchange() {
    final changing = changingUnsent;
    if (changing == null) return null;
    return ExchangeBar(
      kind: ExchangeKind.edit,
      text: changing.attachments.textOr(context.l10n, changing.content),
      onCancel: () {
        stopChangingUnsent();
        FocusScope.of(context).unfocus();
      },
    );
  }

  Widget list() {
    final appTime = context.read<AppTime>();
    final locale = Localizations.localeOf(context);
    final timeFormat = appTime.hourMinuteFormat(locale);
    final dateFormat = appTime.dayMonthFormat(locale);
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
          TypingIndicator(userId: widget.userId, typingNumbers: context.watch<SmsTypingCubit>().state),
          ...viewEntries.map((entry) {
            if (entry is _MessageViewEntry) {
              return SizedBox(
                key: Key(entry.message?.idKey ?? entry.outboxEntry!.idKey),
                child: SmsMessageView(
                  userNumber: widget.userNumber,
                  timeFormat: timeFormat,
                  message: entry.message,
                  outboxMessage: entry.outboxEntry,
                  outboxDeleteEntry: entry.outboxDeleteEntry,
                  userReadedUntil: entry.userReadedUntil,
                  membersReadedUntil: entry.membersReadedUntil,
                  avatarViewMode: AvatarViewMode.none,
                  nameViewMode: (entry.firstInSequence == true) ? NameViewMode.show : NameViewMode.none,
                  handleDelete: handleDelete,
                  handleRetryFailed: widget.onRetryFailed,
                  handleDiscardFailed: widget.onDiscardFailed,
                  handleShare: handleShare,
                  handleDiscardUnsent: widget.onDiscardUnsent,
                  handleChangeUnsent: widget.onResendChanged != null ? handleSetForChangeUnsent : null,
                  senderAllowed: widget.senderAllowed,
                  onRendered: () {
                    final message = entry.message;
                    if (message == null) return;

                    final mine = message.fromPhoneNumber == widget.userNumber;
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
                    dateFormat.format(entry.date.toLocal()),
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
}

sealed class _SmsMessageListViewEntry {}

final class _MessageViewEntry extends _SmsMessageListViewEntry {
  final SmsMessage? message;
  final SmsOutboxMessageEntry? outboxEntry;
  final SmsOutboxMessageDeleteEntry? outboxDeleteEntry;
  final DateTime? userReadedUntil;
  final DateTime? membersReadedUntil;
  final bool? lastInSequence;
  final bool? firstInSequence;

  _MessageViewEntry({
    this.message,
    this.outboxEntry,
    this.outboxDeleteEntry,
    this.userReadedUntil,
    this.membersReadedUntil,
    this.lastInSequence,
    this.firstInSequence,
  });
}

final class _DateViewEntry extends _SmsMessageListViewEntry {
  final DateTime date;

  _DateViewEntry({required this.date});
}

typedef _ComputeParams = ({
  String userId,
  String? userNumber,
  List<SmsMessage> messages,
  List<SmsOutboxMessageEntry> outboxMessages,
  List<SmsOutboxMessageDeleteEntry> outboxMessageDeletes,
  List<SmsMessageReadCursor> readCursors,
  DateTime dueTime,
});

typedef _ComputeResult = ({List<_SmsMessageListViewEntry> entries, DateTime dueTime});

_ComputeResult _computeList(_ComputeParams params) {
  final userId = params.userId;
  final messages = params.messages;
  final outboxMessages = params.outboxMessages;
  final outboxMessageDeletes = params.outboxMessageDeletes;
  final readCursors = params.readCursors;
  final dueTime = params.dueTime;

  final userReadedUntil = readCursors.userReadedUntil(userId);
  final membersReadedUntil = readCursors.participantsReadedUntil(userId);

  final entries = <_SmsMessageListViewEntry>[];

  // A failed send stays at the time it was sent, among the stored messages.
  final thread = OutboxThread.of(messages: messages, outbox: outboxMessages);
  for (final entry in thread.sending) {
    entries.add(_MessageViewEntry(outboxEntry: entry));
  }

  final rows = thread.rows;
  for (var i = 0; i <= rows.length - 1; i++) {
    final row = rows[i];
    final message = row.message;
    final deleteEntry = message == null
        ? null
        : outboxMessageDeletes.firstWhereOrNull((element) => element.idKey == message.idKey);

    final isLast = i == 0;
    final nextRow = isLast ? null : rows[i - 1];

    var lastMsgOfTheDay = false;
    var firstMsgOfTheDay = false;

    if (nextRow != null) {
      lastMsgOfTheDay = nextRow.time.day != row.time.day;
    }

    if (i == rows.length - 1) {
      firstMsgOfTheDay = true;
    } else {
      firstMsgOfTheDay = rows[i + 1].time.day != row.time.day;
    }

    if (lastMsgOfTheDay) {
      entries.add(_DateViewEntry(date: row.time));
    }

    final lastInSequence = isLast || nextRow!.senderNumber != row.senderNumber || lastMsgOfTheDay;
    final firstInSequence = i == rows.length - 1 || rows[i + 1].senderNumber != row.senderNumber || firstMsgOfTheDay;

    entries.add(
      _MessageViewEntry(
        message: message,
        outboxEntry: row.outbox,
        outboxDeleteEntry: deleteEntry,
        userReadedUntil: userReadedUntil,
        membersReadedUntil: membersReadedUntil,
        lastInSequence: lastInSequence,
        firstInSequence: firstInSequence,
      ),
    );
  }

  return (entries: entries, dueTime: dueTime);
}
