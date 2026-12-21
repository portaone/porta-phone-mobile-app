import 'dart:async';

import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';

import 'package:webtrit_phone/features/messaging/messaging.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/utils.dart';

final _logger = Logger('GroupMmsSyncWorker');

/// Keeps the stored group MMS conversations in step with the core, the way
/// [SmsSyncWorker] does for SMS: the user topic lists the user's groups and
/// tells of groups that appear, of mutes and of the user's "delete", and each
/// group has a topic of its own.
///
/// A group the user cleared drops out of the core's list until someone writes
/// to it again; the core then announces it once more on the user topic, which
/// is taken as "read this group afresh", known or not.
class GroupMmsSyncWorker {
  GroupMmsSyncWorker(
    this.client,
    this.groupMmsRepository, {
    this.pageSize = 50,
    this.listThrottle = const Duration(seconds: 1),
    this.roomThrottle = const Duration(seconds: 5),
  });

  final PhoenixSocket client;
  final GroupMmsRepository groupMmsRepository;
  final int pageSize;
  final Duration listThrottle;
  final Duration roomThrottle;

  StreamSubscription? _conversationsSyncSub;
  final Map<int, StreamSubscription> _conversationSyncSubs = {};

  void init() {
    _logger.fine('Initialising...');
    _closeSubs();
    _conversationsSyncSub = _conversationsSyncStream().listen((e) {
      if (e is (Object, StackTrace)) {
        final (error, stackTrace) = e;
        _handleError(error, stackTrace, '_conversationsSyncStream');
      } else {
        _logger.fine('conversations sync event: $e');
      }
    });
  }

  void dispose() {
    _logger.fine('Disposing...');
    _closeSubs();
  }

  Future<void> _conversationSubscribe(int id) async {
    _logger.fine('Subscribing to group $id');

    PhoenixChannel? channel = client.getGroupMmsChannel(id);

    if (channel == null) {
      channel = client.createGroupMmsChannel(id);
      await channel.connect().catchError((e, s) => _handleError(e, s, '_conversationSubscribe.connect.$id'));
    }

    _conversationSyncSubs.putIfAbsent(
      id,
      () => _conversationSyncStream(id, channel!).listen((e) {
        if (e is (Object, StackTrace)) {
          final (error, stackTrace) = e;
          _handleError(error, stackTrace, '_conversationSyncStream.$id');
        } else {
          _logger.fine('group sync event: $id $e');
        }
      }),
    );
  }

  Future<void> _conversationUnsubscribe(int id) async {
    _logger.fine('Unsubscribing from group $id');
    _conversationSyncSubs.remove(id)?.cancel();
    await client.getGroupMmsChannel(id)?.leave().future;
  }

  Stream<dynamic> _conversationsSyncStream() async* {
    while (true) {
      try {
        final userChannel = client.userChannel;
        final connected = userChannel != null && userChannel.state == PhoenixChannelState.joined;
        if (!connected) continue;

        // Buffer updates that may come in a gap between fetching the actual list
        final eventsStream = userChannel.userEvents.transform(BufferTransformer());

        final currentIds = await groupMmsRepository.getConversationIds();
        final actualIds = (await userChannel.groupMmsConversationIds).toSet();

        await Future.forEach(actualIds, _conversationSubscribe);
        final removeIds = currentIds.where((id) => !actualIds.contains(id)).toList();
        await Future.forEach(removeIds, (id) async {
          await _conversationUnsubscribe(id);
          await groupMmsRepository.deleteConversationById(id);
        });
        yield {'actualIds': actualIds, 'removeIds': removeIds};

        eventsIterator:
        await for (final event in eventsStream) {
          yield event;
          switch (event) {
            case GroupMmsConversationJoin groupEvent:
              // A known group comes again when it was cleared and has a new
              // message: its sync restarts, so the snapshot and history are re-read.
              _conversationSyncSubs.remove(groupEvent.conversationId)?.cancel();
              await _conversationSubscribe(groupEvent.conversationId);
            case GroupMmsConversationMuteUpdate groupEvent:
              await groupMmsRepository.upsertConversationMute(groupEvent.conversationId, groupEvent.mute);
            case GroupMmsConversationClearUpdate groupEvent:
              await groupMmsRepository.clearConversation(
                groupEvent.conversationId,
                groupEvent.clearedBefore,
                deleted: true,
              );
            case UserChannelDisconnect _:
              break eventsIterator;
            default:
          }
        }
      } catch (e, s) {
        yield (e, s);
      } finally {
        _closeConversationSubs();
        yield await Future.delayed(listThrottle, () => _kRetryStub);
      }
    }
  }

  Stream<dynamic> _conversationSyncStream(int id, PhoenixChannel channel) async* {
    while (true) {
      try {
        final connected = channel.state == PhoenixChannelState.joined;
        if (!connected) continue;

        // Buffer updates that may come in a gap between fetching and subscribing
        final eventsStream = channel.groupMmsEvents.transform(BufferTransformer());

        // The conversation first, so that the user's state below has a row to
        // belong to; the clear before the history, which it trims.
        final snapshot = await channel.groupMmsConversation;
        await groupMmsRepository.upsertConversation(snapshot.conversation);
        if (snapshot.mute case final mute?) await groupMmsRepository.upsertConversationMute(id, mute);
        if (snapshot.clearedBefore case final clearedBefore?) {
          await groupMmsRepository.clearConversation(id, clearedBefore);
        }
        yield snapshot;

        final cursors = await channel.groupMmsCursors;
        await Future.forEach(cursors, groupMmsRepository.upsertMessageReadCursor);
        yield cursors;

        final newest = await groupMmsRepository.getSyncCursor(id, SmsSyncCursorType.newest);

        if (newest == null) {
          // History comes newest first.
          final messages = await channel.groupMmsMessageHistory(pageSize);
          yield 'Initial messages: ${messages.length}';

          if (messages.isNotEmpty) {
            await groupMmsRepository.upsertMessages(messages.reversed);
            await groupMmsRepository.upsertSyncCursor(id, SmsSyncCursorType.oldest, messages.last.createdAt);
            await groupMmsRepository.upsertSyncCursor(id, SmsSyncCursorType.newest, messages.first.updatedAt);
          }
        } else {
          var pagingTime = newest;

          while (true) {
            // Updates come oldest first.
            final messages = await channel.groupMmsMessageUpdates(pagingTime, pageSize);
            yield 'New messages: ${messages.length}';

            if (messages.isNotEmpty) {
              await groupMmsRepository.upsertMessages(messages);
              pagingTime = messages.last.updatedAt;
              await groupMmsRepository.upsertSyncCursor(id, SmsSyncCursorType.newest, pagingTime);
            }

            if (messages.length < pageSize) break;
          }
        }

        eventsIterator:
        await for (final event in eventsStream) {
          yield event;
          switch (event) {
            case GroupMmsChannelMessageUpdate _:
              await groupMmsRepository.upsertMessage(event.message);
              await groupMmsRepository.upsertSyncCursor(id, SmsSyncCursorType.newest, event.message.updatedAt);
            case GroupMmsChannelCursorSet _:
              await groupMmsRepository.upsertMessageReadCursor(event.cursor);
            case GroupMmsChannelDisconnect _:
              break eventsIterator;
            case GroupMmsChannelUnknown _:
              break;
          }
        }
      } catch (e, s) {
        yield (e, s);
      } finally {
        yield await Future.delayed(roomThrottle, () => _kRetryStub);
      }
    }
  }

  void _closeSubs() {
    _conversationsSyncSub?.cancel();
    _closeConversationSubs();
  }

  void _closeConversationSubs() {
    _conversationSyncSubs.forEach((key, value) => value.cancel());
    _conversationSyncSubs.clear();
  }

  void _handleError(Object error, StackTrace stack, String context) {
    if (error is MessagingSocketException && error.isConnectionLoss) {
      _logger.warning('[$context] Lost to the connection (${error.code}), likely connectivity issues', error, stack);
      return;
    }
    _logger.severe('[$context] An error occurred: $error', error, stack);
    CrashlyticsUtils.recordError(error, stack: stack, reason: 'GroupMmsSyncWorker: $context');
  }
}

const _kRetryStub = 'retry';
