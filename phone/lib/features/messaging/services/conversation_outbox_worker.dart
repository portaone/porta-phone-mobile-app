import 'dart:async';

import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/crashlytics_utils.dart';

import 'messages_outbox_retry_policy.dart';

final _logger = Logger('ConversationOutboxWorker');

/// Sends the deletes, leaves and clears of whole conversations - chats, SMS,
/// group MMS - the user made while the core could not be told, by the rule the
/// message outboxes follow ([MessagesOutboxRetryPolicy]): a send the connection took
/// away spends no attempt. Once the core carries an action out, the conversation
/// goes from this device too. The last attempt, or a refusal, drops the action
/// and the conversation is listed again; nothing waits for the user here.
class ConversationOutboxWorker {
  ConversationOutboxWorker(
    this._client,
    this._chatsRepository,
    this._smsRepository,
    this._groupMmsRepository,
    this._outboxRepository, {
    MessagesOutboxRetryPolicy retryPolicy = const MessagesOutboxRetryPolicy(),
    Duration pause = const Duration(seconds: 1),
  }) : _retryPolicy = retryPolicy,
       _pause = pause;

  final PhoenixSocket _client;
  final ChatsRepository _chatsRepository;
  final SmsRepository _smsRepository;
  final GroupMmsRepository _groupMmsRepository;
  final ConversationOutboxRepository _outboxRepository;
  final MessagesOutboxRetryPolicy _retryPolicy;

  /// The wait between two passes over the outbox.
  final Duration _pause;

  bool _disposed = false;

  void init() {
    _logger.fine('Initialising...');
    Future.doWhile(() async {
      if (_disposed) return false;
      // A pass that throws must not end the loop: the queue would stop for the
      // rest of the session with nothing to say so.
      try {
        final actions = await _outboxRepository.getActions();
        await Future.forEach(actions, _process);
      } catch (e, s) {
        _logger.severe('Pass failed', e, s);
        CrashlyticsUtils.recordError(e, stack: s, reason: 'ConversationOutboxWorker: pass');
      }
      await Future.delayed(_pause);
      return true;
    });
  }

  void dispose() {
    _logger.fine('Disposing...');
    _disposed = true;
  }

  Future<void> _process(ConversationOutboxAction entry) async {
    final channel = switch (entry.kind) {
      ConversationKind.chat => _client.getChatChannel(entry.conversationId),
      ConversationKind.sms => _client.getSmsConversationChannel(entry.conversationId),
      ConversationKind.groupMms => _client.getGroupMmsChannel(entry.conversationId),
    };
    // Not joined yet: it waits, as it does offline, and spends nothing.
    if (channel == null || channel.state != PhoenixChannelState.joined) return;

    try {
      await _carryOut(channel, entry);
      await _outboxRepository.remove(entry.kind, entry.conversationId);
      _logger.info('Done: ${entry.action.name} of ${entry.kind.name} ${entry.conversationId}');
    } catch (e, s) {
      _logger.warning('${entry.action.name} of ${entry.kind.name} ${entry.conversationId} failed', e, s);
      // On a give-up the conversation comes back to the list as the core still has it.
      await _retryPolicy.afterFailure(
        entry.sendAttempts,
        e,
        retryLater: () => _outboxRepository.recordAttempt(entry.incAttempt()),
        giveUp: () => _outboxRepository.remove(entry.kind, entry.conversationId),
        reportGiveUp: () => CrashlyticsUtils.recordError(
          e,
          stack: s,
          reason: 'ConversationOutboxWorker: ${entry.action.name} given up',
        ),
      );
    }
  }

  /// Asks the core for [entry] and, once it has done it, does the same here.
  Future<void> _carryOut(PhoenixChannel channel, ConversationOutboxAction entry) async {
    final id = entry.conversationId;
    switch ((entry.kind, entry.action)) {
      case (ConversationKind.chat, ConversationOutboxActionType.leave):
        await channel.leaveGroup();
        await _chatsRepository.deleteChatById(id);
      case (ConversationKind.chat, _):
        await channel.deleteChatConversation();
        await _chatsRepository.deleteChatById(id);
      case (ConversationKind.sms, _):
        await channel.deleteSmsConversation();
        await _smsRepository.deleteConversationById(id);
      case (ConversationKind.groupMms, _):
        final clearedBefore = await channel.clearGroupMmsConversation();
        await _groupMmsRepository.clearConversation(id, clearedBefore, deleted: true);
    }
  }
}
