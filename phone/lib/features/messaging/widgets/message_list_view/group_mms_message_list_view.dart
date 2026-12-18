import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/models/notifications.dart';
import 'package:webtrit_phone/features/messaging/utils/attachment_actions.dart';
import 'package:webtrit_phone/features/messaging/widgets/attachments/attachment_kind_view.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_bar.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/compose_controller.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/conversation_layout.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/exchange_bar.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/read_only_notice.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

import 'package:webtrit_phone/features/messaging/widgets/message_view/group_mms_message_view.dart';

/// The messages of a group, newest at the bottom, and the field a reply is
/// written in - or, where no reply can go, a notice saying why in its place.
class GroupMmsMessageListView extends StatefulWidget {
  const GroupMmsMessageListView({
    required this.tenantId,
    required this.userId,
    required this.userNumbers,
    required this.userNumber,
    required this.readOnly,
    required this.senderAllowed,
    required this.messages,
    required this.outboxMessages,
    required this.readCursors,
    required this.fetchingHistory,
    required this.historyEndReached,
    required this.onSendMessage,
    required this.userReadUntilUpdate,
    required this.onFetchHistory,
    required this.onRetry,
    required this.onDiscard,
    this.onResendChanged,
    this.attachments,
    this.onNotify,
    super.key,
  });

  final String tenantId;
  final String userId;

  /// Every number of the user's: a message from any of them is the user's own,
  /// whichever of the group's numbers the user writes from.
  final List<String> userNumbers;

  /// The user's number in the group, which replies go from - the first of
  /// them that may send group messages, where one may; null when the user
  /// holds none of the group's numbers any more.
  final String? userNumber;
  final bool readOnly;

  /// Whether [userNumber] may write to a group; false for a toll-free number
  /// where the core does not let such numbers send group messages. The field
  /// then gives way to a notice, and a failed message offers no Retry.
  final bool senderAllowed;
  final List<GroupMmsMessage> messages;
  final List<GroupMmsOutboxMessageEntry> outboxMessages;
  final List<GroupMmsMessageReadCursor> readCursors;
  final bool fetchingHistory;
  final bool historyEndReached;

  /// Answers whether the message was kept for sending; the field keeps the
  /// text and the picked files until it was.
  final Future<bool> Function(String content, String fromNumber, List<ComposeAttachment> files) onSendMessage;
  final void Function(DateTime until) userReadUntilUpdate;
  final Future<void> Function() onFetchHistory;
  final ValueChanged<GroupMmsOutboxMessageEntry> onRetry;

  /// Throws away a message not sent: one that failed, or one whose files are
  /// still on their way.
  final ValueChanged<GroupMmsOutboxMessageEntry> onDiscard;

  /// Sends a failed message again as the user changed it: with this text and
  /// these files, which are those it kept and files picked since.
  final void Function(GroupMmsOutboxMessageEntry entry, String content, List<ComposeAttachment> files)? onResendChanged;

  /// What a group message may carry and its limits; null when it carries no
  /// files, and the attach control is then not there.
  final AttachmentsInfo? attachments;

  /// Says to the user why picked files were not taken.
  final ValueChanged<MessagingNotification>? onNotify;

  @override
  State<GroupMmsMessageListView> createState() => _GroupMmsMessageListViewState();
}

class _GroupMmsMessageListViewState extends State<GroupMmsMessageListView> {
  late final compose = ComposeController();
  late final scrollController = ScrollController();

  /// The failed message of the user's own that is back in the bar, as it was
  /// when it was written, to be changed and sent again.
  GroupMmsOutboxMessageEntry? changingUnsent;

  bool scrolledAway = false;

  @override
  void initState() {
    super.initState();
    scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    scrollController.dispose();
    compose.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = scrollController.position;
    final nearTop = position.maxScrollExtent - position.pixels < 500;
    if (nearTop && !widget.historyEndReached && !widget.fetchingHistory) widget.onFetchHistory();

    final away = position.pixels > 1000;
    if (away != scrolledAway) setState(() => scrolledAway = away);
  }

  void _scrollToBottom() {
    scrollController.animateTo(0, duration: const Duration(milliseconds: 600), curve: Curves.easeInOutExpo);
  }

  Future<void> _send() async {
    final text = compose.input.text;
    final userNumber = widget.userNumber;
    // A text, files, or both; one message whatever the number of files.
    if (!compose.hasSomething || userNumber == null) return;
    final content = compose.content ?? '';

    final changing = changingUnsent;
    if (changing != null) {
      widget.onResendChanged?.call(changing, content, compose.takeAttachments());
      setState(() => changingUnsent = null);
      compose.clearText();
      _scrollToBottom();
      return;
    }

    final files = compose.attachments;
    final kept = await widget.onSendMessage(content, userNumber, files);
    if (!kept || !mounted) return;
    // The files are the message's rows now; files picked meanwhile stay.
    for (final file in files) {
      compose.removeAttachment(file.id);
    }
    // Typed on meanwhile, the field is the user's again and is left alone.
    if (compose.input.text != text) return;
    compose.clearText();
    _scrollToBottom();
  }

  void _sendVoice(ComposeAttachment voice) {
    final userNumber = widget.userNumber;
    if (userNumber == null) return;
    widget.onSendMessage('', userNumber, [voice]);
    _scrollToBottom();
  }

  /// Puts the failed message [entry] back into the bar as it was when it was
  /// written, as the chat's view does: its text in the field and its files
  /// above it, the one it failed for marked.
  void _setForChangeUnsent(GroupMmsOutboxMessageEntry entry) {
    final storage = context.read<AttachmentsOutboxRepository>();
    final files = [
      for (final file in entry.attachments)
        if (file.sourcePath case final sourcePath?)
          ComposeAttachment.stored(file, sourcePath, storage.file(sourcePath)),
    ];
    _removePicked(compose.replaceAttachments(files));
    setState(() => changingUnsent = entry);
    compose.input.text = entry.content;
  }

  /// Leaves the failed message being changed as it was, and the bar empty.
  void _stopChangingUnsent() {
    if (changingUnsent == null) return;
    _removePicked(compose.replaceAttachments(const []));
    compose.clearText();
    setState(() => changingUnsent = null);
  }

  /// Removes from the device those of [files] that are no message's: picked
  /// and not sent. A file of a failed message is its row's.
  void _removePicked(List<ComposeAttachment> files) {
    final storage = context.read<AttachmentsOutboxRepository>();
    for (final file in files) {
      if (!file.stored) storage.removeFiles(file.id);
    }
  }

  /// Hands the files of [message] to another app through the share sheet,
  /// downloading those not on the device yet.
  Future<void> _share(GroupMmsMessage message) async {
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

  /// The bar above the field while a failed message is being changed.
  Widget? _exchange() {
    final changing = changingUnsent;
    if (changing == null) return null;
    return ExchangeBar(
      kind: ExchangeKind.edit,
      text: changing.attachments.textOr(context.l10n, changing.content),
      onCancel: () {
        _stopChangingUnsent();
        FocusScope.of(context).unfocus();
      },
    );
  }

  bool _isMine(String number) => widget.userNumbers.contains(number);

  void _onRendered(GroupMmsMessage message) {
    if (_isMine(message.fromPhoneNumber)) return;

    final readUntil = widget.readCursors.userReadUntil(widget.tenantId, widget.userId);
    if (readUntil == null || message.createdAt.isAfter(readUntil)) widget.userReadUntilUpdate(message.createdAt);
  }

  @override
  Widget build(BuildContext context) {
    final appTime = context.read<AppTime>();
    final locale = Localizations.localeOf(context);
    final timeFormat = appTime.hourMinuteFormat(locale);
    final dateFormat = appTime.dayMonthFormat(locale);
    final readUntil = widget.readCursors.userReadUntil(widget.tenantId, widget.userId);
    // A failed send stays at the time it was sent, among the stored messages.
    final thread = OutboxThread.of(messages: widget.messages, outbox: widget.outboxMessages);
    final rows = thread.rows;

    final children = <Widget>[
      for (final entry in thread.sending)
        GroupMmsMessageView(
          key: ValueKey(entry.idKey),
          isMine: true,
          showSender: false,
          timeFormat: timeFormat,
          outboxEntry: entry,
          onRetry: widget.onRetry,
          onDiscard: widget.onDiscard,
          onChange: widget.onResendChanged != null ? _setForChangeUnsent : null,
          senderAllowed: widget.senderAllowed,
        ),
      for (var i = 0; i < rows.length; i++) ...[
        if (rows[i] case OutboxThreadRow(:final message?))
          GroupMmsMessageView(
            key: ValueKey(message.id),
            isMine: _isMine(message.fromPhoneNumber),
            // Newest first: the one after in the list is the one written before.
            showSender: i == rows.length - 1 || rows[i + 1].senderNumber != message.fromPhoneNumber,
            timeFormat: timeFormat,
            message: message,
            isViewedByUser: readUntil != null && !message.createdAt.isAfter(readUntil),
            onRendered: () => _onRendered(message),
            onShare: _share,
          )
        else
          GroupMmsMessageView(
            key: ValueKey(rows[i].outbox!.idKey),
            isMine: true,
            showSender: false,
            timeFormat: timeFormat,
            outboxEntry: rows[i].outbox,
            onRetry: widget.onRetry,
            onDiscard: widget.onDiscard,
            onChange: widget.onResendChanged != null ? _setForChangeUnsent : null,
            senderAllowed: widget.senderAllowed,
          ),
        if (i == rows.length - 1 || !rows[i + 1].time.toLocal().isSameDay(rows[i].time.toLocal()))
          _DateLabel(dateFormat.format(rows[i].time.toLocal())),
      ],
    ];

    return ConversationLayout(
      list: GestureDetector(
        // Puts the keyboard away; nothing for a screen reader to stop at.
        excludeFromSemantics: true,
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          controller: scrollController,
          reverse: true,
          children: [...children, HistoryFetchIndicator(widget.fetchingHistory), const SizedBox(height: 24)],
        ),
      ),
      bar: _GroupMmsBar(
        readOnly: widget.readOnly,
        member: widget.userNumber != null,
        senderAllowed: widget.senderAllowed,
        compose: compose,
        onSend: _send,
        exchange: _exchange(),
        attachments: widget.attachments,
        onSendVoice: _sendVoice,
        onNotify: widget.onNotify,
      ),
      scrolledAway: scrolledAway,
      onScrollToBottom: _scrollToBottom,
    );
  }
}

/// What is under a group's messages: the field a reply is written in, or,
/// where no reply can go, why not.
class _GroupMmsBar extends StatelessWidget {
  const _GroupMmsBar({
    required this.readOnly,
    required this.member,
    required this.senderAllowed,
    required this.compose,
    required this.onSend,
    required this.exchange,
    required this.attachments,
    required this.onSendVoice,
    required this.onNotify,
  });

  final bool readOnly;

  /// Whether the user still holds one of the group's numbers.
  final bool member;

  /// Whether the user's number in the group may send group messages.
  final bool senderAllowed;

  final ComposeController compose;
  final VoidCallback onSend;
  final Widget? exchange;
  final AttachmentsInfo? attachments;
  final ValueChanged<ComposeAttachment> onSendVoice;
  final ValueChanged<MessagingNotification>? onNotify;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget notice(String text) => ConversationReadOnlyNotice(text: text, identifier: groupMmsReadOnlyNoticeId);
    if (readOnly) return notice(l10n.messaging_MessageListView_groupMmsReadOnly);
    if (!member) return notice(l10n.messaging_MessageListView_groupMmsNotMember);
    if (!senderAllowed) return notice(l10n.messaging_MessageListView_groupMmsTollFree);
    return ComposeBar(
      compose: compose,
      onSend: onSend,
      maxLength: kSmsMessagingMaxLength,
      exchange: exchange,
      attachments: attachments,
      onSendVoice: onSendVoice,
      onNotify: onNotify,
      // A group goes outside the office, where an extension is of no use.
      contactExtensions: false,
    );
  }
}

class _DateLabel extends StatelessWidget {
  const _DateLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Center(
        child: Text(text, style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor)),
      ),
    );
  }
}
