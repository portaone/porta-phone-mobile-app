import 'dart:async';

import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// Sends the SMS messages, deletes and read cursors written while they could
/// not be sent, by the loop and the rule of [MessageOutboxWorker].
class SmsOutboxWorker extends MessageOutboxWorker<SmsOutboxMessageEntry, (SmsMessage, SmsConversation?)> {
  SmsOutboxWorker(
    super.client,
    this._smsRepository,
    this._outboxRepository,
    super.attachmentsOutboxRepository, {
    super.retryPolicy,
    super.pause,
  }) : super(name: 'SmsOutboxWorker');

  final SmsRepository _smsRepository;
  final SmsOutboxRepository _outboxRepository;

  @override
  Future<List<SmsOutboxMessageEntry>> outboxMessages() => _outboxRepository.getOutboxMessages();

  @override
  Future<PhoenixChannel?> messageChannel(SmsOutboxMessageEntry entry) async {
    if (entry.conversationId != null) return client.getSmsConversationChannel(entry.conversationId!);

    // A message to a number with no conversation yet. Further ones written
    // while the first was on its way go to the conversation it made once that
    // is stored: the first goes on the user channel, the rest on the
    // conversation's.
    final conversation = await _smsRepository.findConversationBetweenNumbers(
      entry.fromPhoneNumber,
      entry.toPhoneNumber,
    );
    return conversation != null ? client.getSmsConversationChannel(conversation.id) : client.userChannel;
  }

  @override
  Future<(SmsMessage, SmsConversation?)> sendMessage(PhoenixChannel channel, SmsOutboxMessageEntry entry) =>
      channel.newSmsMessage(entry);

  @override
  Future<void> storeSent((SmsMessage, SmsConversation?) answer) async {
    final (message, conversation) = answer;
    if (conversation != null) await _smsRepository.upsertConversation(conversation);
    await _smsRepository.upsertMessage(message);
  }

  @override
  Future<Object?> removeMessage(SmsOutboxMessageEntry entry) => _outboxRepository.deleteOutboxMessage(entry.idKey);

  @override
  Future<int> forgetUploads(SmsOutboxMessageEntry entry) => _outboxRepository.forgetOutboxMessageUploads(entry);

  @override
  Future<Object?> countMessageFailure(SmsOutboxMessageEntry entry) =>
      _outboxRepository.updateOutboxMessageSending(entry.incAttempt());

  @override
  Future<Object?> failMessage(SmsOutboxMessageEntry entry, String? refusalCode) =>
      _outboxRepository.updateOutboxMessageSending(entry.incAttempt().toFailed(refusalCode));

  @override
  Future<void> processFurtherQueues() async {
    final deletes = await _outboxRepository.getOutboxMessageDeletes();
    await Future.forEach(deletes, _processMessageDelete);

    final cursors = await _outboxRepository.getOutboxReadCursors();
    await Future.forEach(cursors, _processReadCursor);
  }

  Future<void> _processMessageDelete(SmsOutboxMessageDeleteEntry entry) async {
    // Left for the user to retry or discard; the worker does not send it again.
    if (entry.isFailed) return;

    await step(
      context: '_processMessageDelete',
      what: 'message delete',
      failedBefore: entry.sendAttempts,
      channel: () => client.getSmsConversationChannel(entry.conversationId),
      send: (channel) async {
        final message = await channel.deleteSmsMessage(entry);
        await _smsRepository.upsertMessage(message);
        await _outboxRepository.deleteOutboxMessageDelete(entry.id);
        logger.info('Processed delete message: ${message.id}');
      },
      retryLater: () => _outboxRepository.updateOutboxMessageDeleteSending(entry.incAttempts()),
      giveUp: (_) => _outboxRepository.updateOutboxMessageDeleteSending(entry.incAttempts().toFailed()),
    );
  }

  Future<void> _processReadCursor(SmsOutboxReadCursorEntry entry) {
    return step(
      context: '_processReadCursor',
      what: 'read cursor',
      failedBefore: entry.sendAttempts,
      channel: () => client.getSmsConversationChannel(entry.conversationId),
      send: (channel) async {
        final cursor = await channel.setSmsReadCursor(entry);
        await _smsRepository.upsertMessageReadCursor(cursor);
        await _outboxRepository.deleteOutboxReadCursor(entry.conversationId);
        logger.info('Processed read cursor: ${cursor.conversationId}');
      },
      retryLater: () => _outboxRepository.updateOutboxReadCursorAttempts(entry.incAttempts()),
      giveUp: (_) => _outboxRepository.deleteOutboxReadCursor(entry.conversationId),
    );
  }
}
