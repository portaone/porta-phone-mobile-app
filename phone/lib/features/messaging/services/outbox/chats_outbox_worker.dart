import 'dart:async';

import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

/// Sends the chat messages, edits, deletes and read cursors written while
/// they could not be sent, by the loop and the rule of [MessageOutboxWorker].
class ChatsOutboxWorker extends MessageOutboxWorker<ChatOutboxMessageEntry, (ChatMessage, Chat?)> {
  ChatsOutboxWorker(
    super.client,
    this._chatsRepository,
    this._outboxRepository,
    super.attachmentsOutboxRepository, {
    super.retryPolicy,
    super.pause,
  }) : super(name: 'ChatsOutboxWorker');

  final ChatsRepository _chatsRepository;
  final ChatsOutboxRepository _outboxRepository;

  @override
  Future<List<ChatOutboxMessageEntry>> outboxMessages() => _outboxRepository.getChatOutboxMessages();

  @override
  Future<PhoenixChannel?> messageChannel(ChatOutboxMessageEntry entry) async {
    if (entry.chatId != null) return client.getChatChannel(entry.chatId!);

    // A message to a participant with no dialog yet. Further ones written
    // while the first was on its way go to the dialog it made once that is
    // stored: the first goes on the user channel, the rest on the dialog's.
    final chatId = await _chatsRepository.findDialogId(entry.participantId!);
    return chatId != null ? client.getChatChannel(chatId) : client.userChannel;
  }

  @override
  Future<(ChatMessage, Chat?)> sendMessage(PhoenixChannel channel, ChatOutboxMessageEntry entry) =>
      channel.newChatMessage(entry);

  @override
  Future<void> storeSent((ChatMessage, Chat?) answer) async {
    final (message, chat) = answer;
    if (chat != null) await _chatsRepository.upsertChat(chat);
    await _chatsRepository.upsertMessage(message);
  }

  @override
  Future<Object?> removeMessage(ChatOutboxMessageEntry entry) => _outboxRepository.deleteOutboxMessage(entry.idKey);

  @override
  Future<int> forgetUploads(ChatOutboxMessageEntry entry) => _outboxRepository.forgetOutboxMessageUploads(entry);

  @override
  Future<Object?> countMessageFailure(ChatOutboxMessageEntry entry) =>
      _outboxRepository.updateOutboxMessageSending(entry.incAttempt());

  @override
  Future<Object?> failMessage(ChatOutboxMessageEntry entry, String? refusalCode) =>
      _outboxRepository.updateOutboxMessageSending(entry.incAttempt().toFailed(refusalCode));

  @override
  Future<void> processFurtherQueues() async {
    final edits = await _outboxRepository.getChatOutboxMessageEdits();
    await Future.forEach(edits, _processMessageEdit);

    final deletes = await _outboxRepository.getChatOutboxMessageDeletes();
    await Future.forEach(deletes, _processMessageDelete);

    final cursors = await _outboxRepository.getOutboxReadCursors();
    await Future.forEach(cursors, _processReadCursor);
  }

  Future<void> _processMessageEdit(ChatOutboxMessageEditEntry entry) async {
    // Left for the user to retry or discard; the worker does not send it again.
    if (entry.isFailed) return;

    await step(
      context: '_processMessageEdit',
      what: 'message edit',
      failedBefore: entry.sendAttempts,
      channel: () => client.getChatChannel(entry.chatId),
      send: (channel) async {
        final message = await channel.editChatMessage(entry);
        await _chatsRepository.upsertMessage(message);
        await _outboxRepository.deleteOutboxMessageEdit(entry.id);
        logger.fine('Processed edit message: ${message.id}');
      },
      retryLater: () => _outboxRepository.updateOutboxMessageEditSending(entry.incAttempts()),
      giveUp: (_) => _outboxRepository.updateOutboxMessageEditSending(entry.incAttempts().toFailed()),
    );
  }

  Future<void> _processMessageDelete(ChatOutboxMessageDeleteEntry entry) async {
    // Left for the user to retry or discard; the worker does not send it again.
    if (entry.isFailed) return;

    await step(
      context: '_processMessageDelete',
      what: 'message delete',
      failedBefore: entry.sendAttempts,
      channel: () => client.getChatChannel(entry.chatId),
      send: (channel) async {
        final message = await channel.deleteChatMessage(entry);
        await _chatsRepository.upsertMessage(message);
        await _outboxRepository.deleteOutboxMessageDelete(entry.id);
        logger.fine('Processed delete message: ${message.id}');
      },
      retryLater: () => _outboxRepository.updateOutboxMessageDeleteSending(entry.incAttempts()),
      giveUp: (_) => _outboxRepository.updateOutboxMessageDeleteSending(entry.incAttempts().toFailed()),
    );
  }

  Future<void> _processReadCursor(ChatOutboxReadCursorEntry entry) {
    return step(
      context: '_processReadCursor',
      what: 'read cursor',
      failedBefore: entry.sendAttempts,
      channel: () => client.getChatChannel(entry.chatId),
      send: (channel) async {
        final cursor = await channel.setChatReadCursor(entry);
        await _chatsRepository.upsertChatMessageReadCursor(cursor);
        await _outboxRepository.deleteOutboxReadCursor(entry.chatId);
        logger.fine('Processed read cursor: ${entry.chatId}');
      },
      retryLater: () => _outboxRepository.updateOutboxReadCursorAttempts(entry.incAttempts()),
      giveUp: (_) => _outboxRepository.deleteOutboxReadCursor(entry.chatId),
    );
  }
}
