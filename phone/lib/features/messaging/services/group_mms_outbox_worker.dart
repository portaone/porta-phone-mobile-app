import 'dart:async';

import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/crashlytics_utils.dart';

final _logger = Logger('GroupMmsOutboxWorker');

/// Sends the group messages and read cursors written while offline, as
/// [SmsOutboxWorker] does for SMS, by the same rule ([OutboxAttempts]):
/// a send the connection took away spends no attempt, the last one marks a
/// message failed and drops a read cursor.
class GroupMmsOutboxWorker {
  GroupMmsOutboxWorker(
    this._client,
    this._repository,
    this._outboxRepository, {
    OutboxAttempts attempts = const OutboxAttempts(),
    Duration pause = const Duration(seconds: 1),
  }) : _attempts = attempts,
       _pause = pause;

  final PhoenixSocket _client;
  final GroupMmsRepository _repository;
  final GroupMmsOutboxRepository _outboxRepository;
  final OutboxAttempts _attempts;

  /// The wait between two passes over the outbox.
  final Duration _pause;

  bool _disposed = false;

  void init() {
    _logger.fine('Initialising...');

    Future.doWhile(() async {
      if (_disposed) return false;

      // A pass that throws must not end the loop: the outbox would stop for
      // the rest of the session with nothing to say so.
      try {
        final messages = await _outboxRepository.getOutboxMessages();
        await Future.forEach(messages, _processNewMessage);

        final cursors = await _outboxRepository.getOutboxReadCursors();
        await Future.forEach(cursors, _processReadCursor);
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
  }

  Future<void> _processNewMessage(GroupMmsOutboxMessageEntry entry) async {
    // Left for the user to send again or discard.
    if (entry.isFailed) return;

    try {
      // The first message to a new set goes to the user channel. Further ones
      // written while it was on its way go to the group it made once that is
      // stored; the user channel would find the same group, but a group's topic
      // is what the core checks a reply against (the sender's number, a read-only group).
      var conversationId = entry.conversationId;
      conversationId ??= (await _repository.findConversationByPhoneNumbers(entry.phoneNumbers))?.id;

      final channel = conversationId != null ? _client.getGroupMmsChannel(conversationId) : _client.userChannel;
      if (channel == null || channel.state != PhoenixChannelState.joined) return;

      final (message, conversation) = await channel.newGroupMmsMessage(entry);
      await _storeSent(entry, message, conversation);
    } catch (e, s) {
      _logger.warning('Error processing new group message, attempt: ${entry.sendAttempts}', e, s);
      // A refusal - the core refused the message itself and stored nothing -
      // keeps its code, which the bubble shows.
      await _attempts.afterFailure(
        entry.sendAttempts,
        e,
        retryLater: () => _outboxRepository.updateOutboxMessageSending(entry.incAttempt()),
        giveUp: () =>
            _outboxRepository.updateOutboxMessageSending(entry.incAttempt().toFailed(_attempts.refusalCode(e))),
        reportGiveUp: () => _handleError(e, s, '_processNewMessage.afterAttemptsExceeded'),
      );
    }
  }

  /// The core took [entry]: whatever happens to storing its answer, the entry
  /// is done. Storing can fail when the group went from this device meanwhile
  /// (removed by a sync) - the message is on the core then, and the next sync
  /// of the group brings it.
  Future<void> _storeSent(
    GroupMmsOutboxMessageEntry entry,
    GroupMmsMessage message,
    GroupMmsConversation? conversation,
  ) async {
    try {
      if (conversation != null) await _repository.upsertConversation(conversation);
      await _repository.upsertMessage(message);
    } catch (e, s) {
      _logger.warning('Sent group message ${message.id} could not be stored, the sync brings it', e, s);
    }
    await _outboxRepository.deleteOutboxMessage(entry.idKey);
    _logger.info('Processed new message: ${message.id}');
  }

  Future<void> _processReadCursor(GroupMmsOutboxReadCursorEntry entry) async {
    try {
      final channel = _client.getGroupMmsChannel(entry.conversationId);
      if (channel == null || channel.state != PhoenixChannelState.joined) return;

      final cursor = await channel.setGroupMmsReadCursor(entry);
      await _repository.upsertMessageReadCursor(cursor);
      await _outboxRepository.deleteOutboxReadCursor(entry.conversationId);
      _logger.info('Processed read cursor: ${cursor.conversationId}');
    } catch (e, s) {
      _logger.warning('Error processing group read cursor, attempt: ${entry.sendAttempts}', e, s);
      await _attempts.afterFailure(
        entry.sendAttempts,
        e,
        retryLater: () => _outboxRepository.updateOutboxReadCursorAttempts(entry.incAttempts()),
        giveUp: () => _outboxRepository.deleteOutboxReadCursor(entry.conversationId),
        reportGiveUp: () => _handleError(e, s, '_processReadCursor.afterAttemptsExceeded'),
      );
    }
  }

  void _handleError(Object error, StackTrace stack, String context) {
    _logger.severe('[$context] An error occurred: $error', error, stack);
    CrashlyticsUtils.recordError(error, stack: stack, reason: 'GroupMmsOutboxWorker: $context');
  }
}
