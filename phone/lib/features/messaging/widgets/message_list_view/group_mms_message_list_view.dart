import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/extensions/extensions.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/conversation_layout.dart';
import 'package:webtrit_phone/features/messaging/widgets/message_list_view/message_text_field.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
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
    super.key,
  });

  final String tenantId;
  final String userId;

  /// Every number of the user's: a message from any of them is the user's own,
  /// whichever of the group's numbers the user writes from.
  final List<String> userNumbers;

  /// The user's number in the group, which replies go from; null when the
  /// user holds none of the group's numbers any more.
  final String? userNumber;
  final bool readOnly;
  final List<GroupMmsMessage> messages;
  final List<GroupMmsOutboxMessageEntry> outboxMessages;
  final List<GroupMmsMessageReadCursor> readCursors;
  final bool fetchingHistory;
  final bool historyEndReached;

  /// Answers whether the message was kept for sending; the field keeps the
  /// text until it was.
  final Future<bool> Function(String content, String fromNumber) onSendMessage;
  final void Function(DateTime until) userReadUntilUpdate;
  final Future<void> Function() onFetchHistory;
  final ValueChanged<GroupMmsOutboxMessageEntry> onRetry;
  final ValueChanged<GroupMmsOutboxMessageEntry> onDiscard;

  @override
  State<GroupMmsMessageListView> createState() => _GroupMmsMessageListViewState();
}

class _GroupMmsMessageListViewState extends State<GroupMmsMessageListView> {
  late final inputController = TextEditingController();
  late final scrollController = ScrollController();

  bool scrolledAway = false;

  @override
  void initState() {
    super.initState();
    scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    scrollController.dispose();
    inputController.dispose();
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
    final text = inputController.text;
    final content = text.trim();
    final userNumber = widget.userNumber;
    if (content.isEmpty || userNumber == null) return;

    final kept = await widget.onSendMessage(content, userNumber);
    // Typed on meanwhile, the field is the user's again and is left alone.
    if (!kept || !mounted || inputController.text != text) return;
    inputController.text = '';
    _scrollToBottom();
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
        controller: inputController,
        onSend: _send,
      ),
      scrolledAway: scrolledAway,
      onScrollToBottom: _scrollToBottom,
    );
  }
}

/// What is under a group's messages: the field a reply is written in, or,
/// where no reply can go, why not.
class _GroupMmsBar extends StatelessWidget {
  const _GroupMmsBar({required this.readOnly, required this.member, required this.controller, required this.onSend});

  final bool readOnly;

  /// Whether the user still holds one of the group's numbers.
  final bool member;

  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (readOnly) return GroupMmsReadOnlyNotice(text: l10n.messaging_MessageListView_groupMmsReadOnly);
    if (!member) return GroupMmsReadOnlyNotice(text: l10n.messaging_MessageListView_groupMmsNotMember);
    return MessageTextField(controller: controller, onSend: onSend, maxLength: kSmsMessagingMaxLength);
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

/// Where the reply field would be, for a group no reply can go to: one with
/// more recipients than the provider takes, or one whose numbers the user
/// holds none of any more. The messages can still be read.
class GroupMmsReadOnlyNotice extends StatelessWidget {
  const GroupMmsReadOnlyNotice({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SemanticId(
      identifier: groupMmsReadOnlyNoticeId,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: theme.hintColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
            ),
          ],
        ),
      ),
    );
  }
}
