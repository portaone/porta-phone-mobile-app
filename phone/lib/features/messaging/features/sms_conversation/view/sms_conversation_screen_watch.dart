import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/app/keys.dart';
import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/l10n/l10n.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/widgets/widgets.dart';

/// An SMS conversation on a watch: the thread with Reply on the edge; no
/// menu: muting and deleting the conversation stay on the phone. From a
/// number of the user's that may not send texts there is no Reply, and the
/// phone's notice says why in its place.
class SmsConversationScreenWatch extends StatelessWidget {
  const SmsConversationScreenWatch({
    super.key,
    required this.state,
    required this.userId,
    required this.userNumber,
    required this.title,
    this.senderAllowed = true,
  });

  final SmsConversationState state;
  final String userId;

  /// The user's own number of the two, when it is known.
  final String? userNumber;

  final String title;

  /// Whether [userNumber] may send texts; false, the thread takes no reply.
  final bool senderAllowed;

  @override
  Widget build(BuildContext context) {
    final conversationCubit = context.read<SmsConversationCubit>();
    final state = this.state;
    final ready = state is SCSReady ? state : null;
    return Scaffold(
      body: SemanticId(
        identifier: smsConversationScreenId,
        child: ConversationWatchThread(
          title: title,
          messages: ready == null ? null : _messages(context, ready),
          failed: state is SCSError,
          onRetry: conversationCubit.restart,
          onSend: conversationCubit.sendMessage,
          onTyping: () => context.read<SmsTypingCubit>().sendTyping(),
          onFetchHistory: ready != null && !ready.historyEndReached && !ready.fetchingHistory
              ? conversationCubit.fetchHistory
              : null,
          onRead: conversationCubit.userReadedUntilUpdate,
          readUntil: ready?.readCursors.userReadedUntil(userId),
          maxLength: kAppMessagingMaxLength,
          readOnlyNote: senderAllowed ? null : context.l10n.messaging_MessageListView_smsTollFree,
          readOnlyNoteIdentifier: smsReadOnlyNoticeId,
        ),
      ),
    );
  }

  /// Newest first, as the thread draws them: what is still going out, then
  /// what the server has; a message the network refused says so under it.
  /// A send the outbox gave up on says so too, as on the phone ("Not sent",
  /// "Not deleted"), and stays at the time it was sent, among the stored
  /// ones. Sending it again or discarding it stays on the phone.
  List<ConversationWatchMessage> _messages(BuildContext context, SCSReady state) {
    final deletes = {for (final entry in state.outboxMessageDeletes) entry.idKey: entry};

    final l10n = context.l10n;

    ConversationWatchMessage sending(SmsOutboxMessageEntry entry) => ConversationWatchMessage(
      key: entry.idKey,
      // A watch shows no files: they are a line of text above the message's own.
      text: [?entry.attachments.line(l10n), if (entry.content.isNotEmpty) entry.content].join('\n'),
      mine: true,
      time: entry.isFailed ? entry.createdAt : null,
      mark: entry.isFailed ? null : ConversationWatchMark.pending,
      note: SmsOutboxFailure.of(message: entry)?.nameL10n(context),
    );

    ConversationWatchMessage stored(SmsMessage message) => ConversationWatchMessage(
      key: message.idKey,
      text: message.deletedAt != null || deletes[message.idKey]?.isFailed == false
          ? l10n.messaging_MessageView_deleted
          : [?message.attachments.line(l10n), if (message.content.isNotEmpty) message.content].join('\n'),
      mine: message.fromPhoneNumber == userNumber,
      time: message.createdAt,
      mark: message.fromPhoneNumber != userNumber
          ? null
          : switch (message.sendingStatus) {
              // A stored message is past the outbox.
              SendingStatus.pending || SendingStatus.notSent => null,
              SendingStatus.waiting => ConversationWatchMark.pending,
              SendingStatus.sent => ConversationWatchMark.sent,
              // Not sent: the note says so, and no mark says otherwise.
              SendingStatus.notDelivered => null,
              SendingStatus.delivered => ConversationWatchMark.delivered,
            },
      note: message.sendingStatus == SendingStatus.notDelivered
          ? message.sendingStatus.nameL10n(context)
          : SmsOutboxFailure.of(delete: deletes[message.idKey])?.nameL10n(context),
    );

    final thread = OutboxThread.of(messages: state.messages, outbox: state.outboxMessages);
    return [
      for (final entry in thread.sending) sending(entry),
      for (final row in thread.rows) row.outbox != null ? sending(row.outbox!) : stored(row.message!),
    ];
  }
}
