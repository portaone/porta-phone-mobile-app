import 'dart:async';

import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';
import 'package:stream_transform/stream_transform.dart';

import 'package:webtrit_phone/features/features.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/crashlytics_utils.dart';

import 'chat_outbox_attempts.dart';

final _logger = Logger('ChatsOutboxWorker');

/// A worker class responsible for handling the outbox of chat messages.
///
/// This class manages the sending of messages that are queued in the outbox,
/// ensuring that they are delivered to their intended recipients. It retries a
/// failed send on later passes, and once [ChatOutboxAttempts] says it is the
/// last one, marks the entry failed and leaves it to the user.
class ChatsOutboxWorker {
  ChatsOutboxWorker(
    this._client,
    this._chatsRepository,
    this._outboxRepository, {
    ChatOutboxAttempts attempts = const ChatOutboxAttempts(),
    Duration pause = const Duration(seconds: 1),
  }) : _attempts = attempts,
       _pause = pause;

  final PhoenixSocket _client;
  final ChatsRepository _chatsRepository;
  final ChatsOutboxRepository _outboxRepository;
  final ChatOutboxAttempts _attempts;

  /// The wait between two passes over the outbox.
  final Duration _pause;

  bool _disposed = false;

  StreamSubscription<ChatMessageUpdate>? _storedSub;

  void init() {
    _logger.fine('Initialising...');

    _storedSub = _chatsRepository.eventBus.whereType<ChatMessageUpdate>().listen(_onMessageStored);

    /// Continuously processes messages, edits, deletes, and read cursors from the outbox repository
    /// until the worker is disposed. The loop waits [_pause] between passes.
    Future.doWhile(() async {
      if (_disposed) return false;

      // A pass that throws must not end the loop: the outbox would stop for
      // the rest of the session with nothing to say so.
      try {
        final messages = await _outboxRepository.getChatOutboxMessages();
        await Future.forEach(messages, (entry) => _processNewMessage(entry));

        final edits = await _outboxRepository.getChatOutboxMessageEdits();
        await Future.forEach(edits, (entry) => _processMessageEdit(entry));

        final deletes = await _outboxRepository.getChatOutboxMessageDeletes();
        await Future.forEach(deletes, (entry) => _processMessageDelete(entry));

        final cursors = await _outboxRepository.getOutboxReadCursors();
        await Future.forEach(cursors, (entry) => _processReadCursor(entry));
      } catch (e, s) {
        _handleError(e, s, 'pass');
      }

      await Future.delayed(_pause);
      return true;
    });
  }

  void dispose() {
    _logger.fine('Disposing...');
    _disposed = true;
    _storedSub?.cancel();
  }

  /// Drops the outbox entries a message stored from the server shows to be
  /// carried out already, whichever path it came by ([ChatsOutboxRepository.dropSettledBy]).
  void _onMessageStored(ChatMessageUpdate event) {
    if (_disposed) return;
    _outboxRepository.dropSettledBy([event.message]);
  }

  /// Processes a new message from the chat outbox.
  ///
  /// This method handles the logic for processing a new message entry
  /// from the chat outbox. It performs necessary actions to ensure the
  /// message is properly handled and sent.
  ///
  /// [outboxEntry] The entry of the message in the chat outbox that needs to be processed.
  ///
  /// Returns a [Future] that completes when the message processing is done.
  Future _processNewMessage(ChatOutboxMessageEntry outboxEntry) async {
    // Left for the user to retry or discard; the worker does not send it again.
    if (outboxEntry.isFailed) return;

    try {
      final PhoenixChannel? channel;
      // Check if it's message for existed chat or for virtual dialog with designated participant
      if (outboxEntry.chatId != null) {
        channel = _client.getChatChannel(outboxEntry.chatId!);
      } else {
        // Check if dialog with participant already created, if so use it
        // Can happen when user wrore many messages to the same new participant being offline
        // and after first message the dialog was created rest of the messages can go to the new dialog
        final chatId = await _chatsRepository.findDialogId(outboxEntry.participantId!);
        chatId != null ? channel = _client.getChatChannel(chatId) : channel = _client.userChannel;
      }

      if (channel == null) return;
      if (channel.state != PhoenixChannelState.joined) return;

      final (message, chat) = await channel.newChatMessage(outboxEntry);
      // Once the core took the message, the entry is done whatever happens to
      // storing the answer: sent again, it would be answered with the same
      // stored message and, if the store went on failing, end as a failed
      // message the other side has long had. The message is on the core, and
      // the next sync brings it.
      try {
        if (chat != null) await _chatsRepository.upsertChat(chat);
        await _chatsRepository.upsertMessage(message);
      } catch (e, s) {
        _logger.warning('Sent message ${outboxEntry.idKey} could not be stored, the sync brings it', e, s);
      }
      await _outboxRepository.deleteOutboxMessage(outboxEntry.idKey);
      _logger.fine('Processed new message: ${message.id}');
    } catch (e, s) {
      _logger.severe('Error processing new message, attempt: ${outboxEntry.sendAttempts}', e, s);
      await _afterFailure(
        outboxEntry.sendAttempts,
        e,
        s,
        context: '_processNewMessage',
        retryLater: () => _outboxRepository.updateOutboxMessageSending(outboxEntry.incAttempt()),
        giveUp: () => _outboxRepository.updateOutboxMessageSending(outboxEntry.incAttempt().toFailed()),
      );
    }
  }

  /// Processes the message edit entry.
  ///
  /// This method handles the editing of a message in the chat outbox.
  ///
  /// [messageEdit] The entry containing the details of the message to be edited.
  ///
  /// Returns a [Future] that completes when the message edit process is finished.
  Future _processMessageEdit(ChatOutboxMessageEditEntry messageEdit) async {
    // Left for the user to retry or discard; the worker does not send it again.
    if (messageEdit.isFailed) return;

    try {
      final channel = _client.getChatChannel(messageEdit.chatId);
      if (channel == null) return;
      if (channel.state != PhoenixChannelState.joined) return;

      final message = await channel.editChatMessage(messageEdit);
      await _chatsRepository.upsertMessage(message);
      await _outboxRepository.deleteOutboxMessageEdit(messageEdit.id);
      _logger.fine('Processed edit message: ${message.id}');
    } catch (e, s) {
      _logger.severe('Error processing message edit, attempt: ${messageEdit.sendAttempts}', e, s);
      await _afterFailure(
        messageEdit.sendAttempts,
        e,
        s,
        context: '_processMessageEdit',
        retryLater: () => _outboxRepository.updateOutboxMessageEditSending(messageEdit.incAttempts()),
        giveUp: () => _outboxRepository.updateOutboxMessageEditSending(messageEdit.incAttempts().toFailed()),
      );
    }
  }

  /// Processes the deletion of a chat message.
  ///
  /// This method handles the deletion of a chat message from the outbox.
  ///
  /// [messageDelete] The entry representing the chat message to be deleted.
  ///
  /// Returns a [Future] that completes when the message deletion process is finished.
  Future _processMessageDelete(ChatOutboxMessageDeleteEntry messageDelete) async {
    // Left for the user to retry or discard; the worker does not send it again.
    if (messageDelete.isFailed) return;

    try {
      final channel = _client.getChatChannel(messageDelete.chatId);
      if (channel == null) return;
      if (channel.state != PhoenixChannelState.joined) return;

      final message = await channel.deleteChatMessage(messageDelete);
      await _chatsRepository.upsertMessage(message);
      await _outboxRepository.deleteOutboxMessageDelete(messageDelete.id);
      _logger.fine('Processed delete message: ${message.id}');
    } catch (e, s) {
      _logger.warning('Error processing message delete, attempt: ${messageDelete.sendAttempts}', e, s);
      await _afterFailure(
        messageDelete.sendAttempts,
        e,
        s,
        context: '_processMessageDelete',
        retryLater: () => _outboxRepository.updateOutboxMessageDeleteSending(messageDelete.incAttempts()),
        giveUp: () => _outboxRepository.updateOutboxMessageDeleteSending(messageDelete.incAttempts().toFailed()),
      );
    }
  }

  /// Processes the read cursor entry for the chat outbox.
  ///
  /// This method handles the logic for processing a read cursor entry,
  /// which is used to track the read status of messages in the chat outbox.
  ///
  /// [readCursor] The read cursor entry to be processed.
  ///
  /// Returns a [Future] that completes when the processing is done.
  Future _processReadCursor(ChatOutboxReadCursorEntry readCursor) async {
    try {
      final channel = _client.getChatChannel(readCursor.chatId);
      if (channel == null) return;
      if (channel.state != PhoenixChannelState.joined) return;

      final cursor = await channel.setChatReadCursor(readCursor);
      await _chatsRepository.upsertChatMessageReadCursor(cursor);
      await _outboxRepository.deleteOutboxReadCursor(readCursor.chatId);
      _logger.fine('Processed read cursor: ${readCursor.chatId}');
    } catch (e, s) {
      _logger.warning('Error processing read cursor, attempt: ${readCursor.sendAttempts}', e, s);
      await _afterFailure(
        readCursor.sendAttempts,
        e,
        s,
        context: '_processReadCursor',
        retryLater: () => _outboxRepository.updateOutboxReadCursorAttempts(readCursor.incAttempts()),
        giveUp: () => _outboxRepository.deleteOutboxReadCursor(readCursor.chatId),
      );
    }
  }

  /// Applies [_attempts] to an entry whose send has just failed. A send the
  /// connection took away changes nothing. Otherwise [retryLater] counts the
  /// failure and leaves the entry for the next pass, [giveUp] ends the
  /// entry's sending and the failure is reported.
  ///
  /// Both write only the count and the state of an entry still in the
  /// outbox: one removed while its send was waiting stays removed.
  ///
  /// What giving up means is the caller's. A message, an edit and a delete are
  /// the user's own words and acts, so they are kept and shown as failed; a
  /// read cursor is dropped, since the next message read moves it further
  /// anyway and nobody waits for it.
  Future<void> _afterFailure(
    int failedBefore,
    Object error,
    StackTrace stack, {
    required String context,
    required Future<Object?> Function() retryLater,
    required Future<Object?> Function() giveUp,
  }) async {
    // The entry waits for the next connection as is, as it does offline.
    if (_attempts.isLost(error)) return;

    if (_attempts.isLast(failedBefore, error)) {
      await giveUp();
      _handleError(error, stack, '$context.afterAttemptsExceeded');
    } else {
      await retryLater();
    }
  }

  void _handleError(Object error, StackTrace stack, String context) {
    _logger.severe('[$context] An error occurred: $error', error, stack);
    CrashlyticsUtils.recordError(error, stack: stack, reason: 'ChatsOutboxWorker: $context');
  }
}
