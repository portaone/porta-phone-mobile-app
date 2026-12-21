import 'dart:async';

import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// Sends the group messages and read cursors written while they could not be
/// sent, by the loop and the rule of [MessageOutboxWorker].
class GroupMmsOutboxWorker
    extends MessageOutboxWorker<GroupMmsOutboxMessageEntry, (GroupMmsMessage, GroupMmsConversation?)> {
  GroupMmsOutboxWorker(
    super.client,
    this._groupMmsRepository,
    this._outboxRepository,
    super.attachmentsOutboxRepository, {
    super.retryPolicy,
    super.pause,
  }) : super(name: 'GroupMmsOutboxWorker');

  final GroupMmsRepository _groupMmsRepository;
  final GroupMmsOutboxRepository _outboxRepository;

  @override
  Future<List<GroupMmsOutboxMessageEntry>> outboxMessages() => _outboxRepository.getOutboxMessages();

  @override
  Future<PhoenixChannel?> messageChannel(GroupMmsOutboxMessageEntry entry) async {
    // The first message to a new set goes to the user channel. Further ones
    // written while it was on its way go to the group it made once that is
    // stored; the user channel would find the same group, but a group's topic
    // is what the core checks a reply against (the sender's number, a read-only group).
    var conversationId = entry.conversationId;
    conversationId ??= (await _groupMmsRepository.findConversationByPhoneNumbers(entry.phoneNumbers))?.id;

    return conversationId != null ? client.getGroupMmsChannel(conversationId) : client.userChannel;
  }

  @override
  Future<(GroupMmsMessage, GroupMmsConversation?)> sendMessage(
    PhoenixChannel channel,
    GroupMmsOutboxMessageEntry entry,
  ) => channel.newGroupMmsMessage(entry);

  @override
  Future<void> storeSent((GroupMmsMessage, GroupMmsConversation?) answer) async {
    final (message, conversation) = answer;
    if (conversation != null) await _groupMmsRepository.upsertConversation(conversation);
    await _groupMmsRepository.upsertMessage(message);
  }

  @override
  Future<Object?> removeMessage(GroupMmsOutboxMessageEntry entry) => _outboxRepository.deleteOutboxMessage(entry.idKey);

  @override
  Future<int> forgetUploads(GroupMmsOutboxMessageEntry entry) => _outboxRepository.forgetOutboxMessageUploads(entry);

  @override
  Future<Object?> countMessageFailure(GroupMmsOutboxMessageEntry entry) =>
      _outboxRepository.updateOutboxMessageSending(entry.incAttempt());

  @override
  Future<Object?> failMessage(GroupMmsOutboxMessageEntry entry, String? refusalCode) =>
      _outboxRepository.updateOutboxMessageSending(entry.incAttempt().toFailed(refusalCode));

  @override
  Future<void> processFurtherQueues() async {
    final cursors = await _outboxRepository.getOutboxReadCursors();
    await Future.forEach(cursors, _processReadCursor);
  }

  Future<void> _processReadCursor(GroupMmsOutboxReadCursorEntry entry) {
    return step(
      context: '_processReadCursor',
      what: 'read cursor',
      failedBefore: entry.sendAttempts,
      channel: () => client.getGroupMmsChannel(entry.conversationId),
      send: (channel) async {
        final cursor = await channel.setGroupMmsReadCursor(entry);
        await _groupMmsRepository.upsertMessageReadCursor(cursor);
        await _outboxRepository.deleteOutboxReadCursor(entry.conversationId);
        logger.info('Processed read cursor: ${cursor.conversationId}');
      },
      retryLater: () => _outboxRepository.updateOutboxReadCursorAttempts(entry.incAttempts()),
      giveUp: (_) => _outboxRepository.deleteOutboxReadCursor(entry.conversationId),
    );
  }
}
