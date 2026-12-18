import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:clock/clock.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:phoenix_socket/phoenix_socket.dart';
import 'package:uuid/uuid.dart';

import 'package:webtrit_phone/app/notifications/models/notification.dart';
import 'package:webtrit_phone/features/messaging/extensions/phoenix_socket.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/utils/crashlytics_utils.dart';

import '../../../models/models.dart';

part 'group_mms_conversation_state.dart';

part 'group_mms_conversation_cubit.freezed.dart';

final _logger = Logger('GroupMmsConversationCubit');

/// One group MMS conversation on screen: a stored one, opened by its id, or a
/// new set of numbers whose first message will make it.
class GroupMmsConversationCubit extends Cubit<GroupMmsConversationState> {
  GroupMmsConversationCubit(
    this._client,
    this._repository,
    this._outboxRepository,
    this._conversationOutbox, {
    int? conversationId,
    List<String> numbers = const [],
    AttachmentsOutboxRepository? attachmentsOutboxRepository,
    void Function(Notification notification)? submitNotification,
  }) : _attachmentsOutboxRepository = attachmentsOutboxRepository,
       _submitNotification = submitNotification,
       assert(conversationId != null || numbers.length > 2, 'a group is opened by its id or by its numbers'),
       _conversationId = conversationId,
       super(GroupMmsConversationState(numbers: numbers.toSet().toList()..sort())) {
    _init();
  }

  final PhoenixSocket _client;
  final GroupMmsRepository _repository;
  final GroupMmsOutboxRepository _outboxRepository;
  final ConversationOutboxRepository _conversationOutbox;
  final int? _conversationId;

  /// Removes the files of a message the user throws away; absent where
  /// messages carry no files.
  final AttachmentsOutboxRepository? _attachmentsOutboxRepository;

  /// Where the user is told of a request that did not go through.
  final void Function(Notification notification)? _submitNotification;

  StreamSubscription? _eventsSub;
  StreamSubscription? _outboxSub;
  StreamSubscription? _readCursorsSub;

  void restart() {
    _cancelSubs();
    _eventsSub = null;
    _outboxSub = null;
    _readCursorsSub = null;
    emit(GroupMmsConversationState(numbers: state.numbers));
    _init();
  }

  Future<void> _init() async {
    try {
      // Listening before the read: the group may be stored while it is read,
      // and an event of it then adopts it (see _onEvent).
      _eventsSub = _repository.eventBus.listen(_onEvent);

      final conversationId = _conversationId;
      final conversation = conversationId != null
          ? await _repository.getConversation(conversationId)
          : await _repository.findConversationByPhoneNumbers(state.numbers);
      if (isClosed || state.conversation != null) return;

      if (conversation == null && conversationId != null) {
        // Opened by id, which only a stored group is (a push of a group not
        // stored yet opens the list): it went from this device in between, and
        // an event of it is adopted should it come back.
        _logger.info('Waiting for group $conversationId to be synced');
        return;
      }

      emit(
        state.copyWith(
          status: GroupMmsConversationStatus.ready,
          conversation: conversation,
          numbers: conversation?.phoneNumbers ?? state.numbers,
        ),
      );

      _outboxSub ??= _outboxRepository.watchOutboxMessages().listen(_onOutbox);
      if (conversation != null) await _initMessages(conversation.id);
    } catch (e, s) {
      _logger.warning('_init failed', e, s);
      if (!isClosed) emit(state.copyWith(status: GroupMmsConversationStatus.error));
    }
  }

  Future<void> _initMessages(int conversationId) async {
    final oldest = await _repository.getSyncCursor(conversationId, SmsSyncCursorType.oldest);
    final stored = await _repository.getMessageHistory(conversationId, to: oldest);
    if (isClosed) return;
    // What arrived while the history was read is newer than the read: merged
    // over it, not lost under it.
    final messages = state.messages.reversed.fold(stored, (list, message) => list.mergeUpdateWith(message));
    emit(state.copyWith(messages: messages));

    _readCursorsSub?.cancel();
    _readCursorsSub = _repository.watchMessageReadCursors(conversationId).listen((cursors) {
      if (!isClosed) emit(state.copyWith(readCursors: cursors));
    });
  }

  void _onEvent(GroupMmsEvent event) {
    final conversation = state.conversation;

    switch (event) {
      case GroupMmsConversationUpdate(conversation: final updated):
        if (conversation == null) {
          // The group this screen waits for: the one it was opened by, or the
          // one the first message made of its numbers.
          final awaited = _conversationId != null
              ? updated.id == _conversationId
              : GroupMmsConversation.numbersKey(updated.phoneNumbers) == GroupMmsConversation.numbersKey(state.numbers);
          if (!awaited) return;

          emit(
            state.copyWith(
              status: GroupMmsConversationStatus.ready,
              conversation: updated,
              numbers: updated.phoneNumbers,
            ),
          );
          // Also after a load that failed: the outbox was never watched then.
          _outboxSub ??= _outboxRepository.watchOutboxMessages().listen(_onOutbox);
          _initMessages(updated.id)
              .catchError((Object e, StackTrace s) => _logger.warning('_initMessages failed', e, s));
        } else if (updated.id == conversation.id) {
          emit(state.copyWith(conversation: updated));
        }
      case GroupMmsConversationRemove(:final conversationId) || GroupMmsConversationCleared(:final conversationId):
        // Deleted here or on another device: the history this screen holds is gone.
        if (conversationId == conversation?.id) emit(state.copyWith(status: GroupMmsConversationStatus.left));
      case GroupMmsMessageUpdate(:final message):
        if (message.conversationId == conversation?.id) {
          emit(state.copyWith(messages: state.messages.mergeUpdateWith(message)));
        }
      case GroupMmsReadCursorUpdate() || GroupMmsAttachmentsRemove():
        break;
    }
  }

  void _onOutbox(List<GroupMmsOutboxMessageEntry> entries) {
    if (isClosed) return;
    final key = GroupMmsConversation.numbersKey(state.numbers);
    final mine = entries.where((e) => GroupMmsConversation.numbersKey(e.phoneNumbers) == key).toList();
    emit(state.copyWith(outboxMessages: mine));
  }

  /// Queues [content] and the picked [files] from the user's [fromNumber],
  /// which must be a number of the group. Files that do not fit one message
  /// by [limits] go as several, in the order picked and the text with the
  /// first, as in an SMS: the bar asked the user before it came to this.
  /// Answers whether everything was kept for sending, so the field is
  /// emptied only then.
  Future<bool> sendMessage(
    String content,
    String fromNumber, {
    List<ComposeAttachment> files = const [],
    AttachmentsInfo? limits,
  }) async {
    if (state.readOnly || !state.numbers.contains(fromNumber)) return false;
    final messages = limits != null ? AttachmentChecks(limits).messagesOf(files) : [files];

    final started = DateTime.now();
    for (final (index, filesOfMessage) in messages.indexed) {
      // A second apart, the least the outbox tells times by: the files of
      // the messages are then made in the order of the messages, and so the
      // messages go in it.
      final now = started.add(Duration(seconds: index));
      if (!await _queue(index == 0 ? content : '', fromNumber, filesOfMessage, now)) return false;
    }
    return true;
  }

  Future<bool> _queue(String content, String fromNumber, List<ComposeAttachment> files, DateTime now) async {
    final entry = GroupMmsOutboxMessageEntry(
      idKey: const Uuid().v4(),
      fromPhoneNumber: fromNumber,
      toPhoneNumbers: state.numbers.where((n) => n != fromNumber).toList(),
      content: content,
      conversationId: state.conversation?.id,
      createdAt: now,
      attachments: [for (final (position, file) in files.indexed) file.toOutbox(position, now)],
    );
    try {
      await _outboxRepository.upsertOutboxMessage(entry);
      return true;
    } catch (e, s) {
      // The group went from this device a moment ago - its row is what the
      // entry points at. Sent by its numbers instead, it finds or makes the
      // group again, as a reply whose group was removed later does.
      _logger.warning('sendMessage to group ${entry.conversationId} failed, sending by numbers', e, s);
    }
    try {
      await _outboxRepository.upsertOutboxMessage(
        GroupMmsOutboxMessageEntry(
          idKey: entry.idKey,
          fromPhoneNumber: entry.fromPhoneNumber,
          toPhoneNumbers: entry.toPhoneNumbers,
          content: entry.content,
          createdAt: entry.createdAt,
          attachments: entry.attachments,
        ),
      );
      return true;
    } catch (e, s) {
      _logger.warning('sendMessage failed', e, s);
      CrashlyticsUtils.recordError(e, stack: s, reason: 'GroupMmsConversationCubit.sendMessage');
      return false;
    }
  }

  Future<void> retryFailed(GroupMmsOutboxMessageEntry entry) => _outboxRepository.retryOutboxMessage(entry);

  /// Throws away a message not sent yet, with its files: one the outbox gave
  /// up on, or one whose files are still on their way.
  Future<void> discardFailed(GroupMmsOutboxMessageEntry entry) async {
    await _outboxRepository.deleteOutboxMessage(entry.idKey);
    await _attachmentsOutboxRepository?.discardFiles(entry.attachments);
  }

  /// Sends the failed [entry] again as the user changed it: with [content]
  /// and [files], those of its files the user kept and files picked since,
  /// as [ConversationCubit.resendChanged] does for a chat. It stays the same
  /// message; files over what one message carries by [limits] go as further
  /// messages from the same number.
  Future<void> resendChanged(
    GroupMmsOutboxMessageEntry entry,
    String content, {
    List<ComposeAttachment> files = const [],
    AttachmentsInfo? limits,
  }) async {
    final messages = limits != null ? AttachmentChecks(limits).messagesOf(files) : [files];
    final now = DateTime.now();
    final storedById = {for (final file in entry.attachments) file.id: file};
    final kept = [
      for (final (position, file) in messages.first.indexed)
        storedById[file.id]?.copyWithPosition(position) ?? file.toOutbox(position, now),
    ];
    final removed = await _outboxRepository.replaceOutboxMessage(entry.copyWith(content: content), kept);
    await _attachmentsOutboxRepository?.discardFiles(removed);

    for (final further in messages.skip(1)) {
      await sendMessage('', entry.fromPhoneNumber, files: further);
    }
  }

  Future<void> userReadUntilUpdate(DateTime time) async {
    final conversationId = state.conversation?.id;
    if (conversationId == null) return;
    await _outboxRepository.upsertOutboxReadCursor(
      GroupMmsOutboxReadCursorEntry(conversationId: conversationId, time: time),
    );
  }

  Future<void> fetchHistory() async {
    final conversationId = state.conversation?.id;
    final topMessage = state.messages.lastOrNull;
    if (conversationId == null || topMessage == null || state.fetchingHistory || state.historyEndReached) return;

    emit(state.copyWith(fetchingHistory: true));
    try {
      final oldest = await _repository.getSyncCursor(conversationId, SmsSyncCursorType.oldest);
      var messages = await _repository.getMessageHistory(conversationId, from: topMessage.createdAt, to: oldest);

      // Only the core can say the history ended; without its channel joined
      // nothing is known, and the next scroll asks again.
      var endReached = false;
      final channel = _client.getGroupMmsChannel(conversationId);
      if (messages.isEmpty && channel != null && channel.state == PhoenixChannelState.joined) {
        final fetched = await channel.groupMmsMessageHistory(50, createdBefore: topMessage.createdAt);
        endReached = fetched.isEmpty;
        if (fetched.isNotEmpty) {
          messages = await _repository.upsertMessages(fetched, silent: true);
          await _repository.upsertSyncCursor(conversationId, SmsSyncCursorType.oldest, fetched.last.createdAt);
        }
      }

      if (isClosed) return;
      emit(
        state.copyWith(
          fetchingHistory: false,
          historyEndReached: endReached,
          messages: [...state.messages, ...messages],
        ),
      );
    } catch (e, s) {
      _logger.warning('fetchHistory failed', e, s);
      if (!isClosed) emit(state.copyWith(fetchingHistory: false));
    }
  }

  /// Mutes the group for [duration], or for good when it is null.
  Future<void> muteFor(Duration? duration) {
    final until = duration == null ? null : clock.now().add(duration);
    return _onChannel('muteFor', (id, channel) async {
      await _repository.upsertConversationMute(id, await channel.muteGroupMmsConversation(until));
    });
  }

  Future<void> unmute() {
    return _onChannel('unmute', (id, channel) async {
      await _repository.upsertConversationMute(id, await channel.unmuteGroupMmsConversation());
    });
  }

  /// "Delete" for this user only: the others in the group keep their history.
  /// What the user wrote to the group and is not sent yet goes too: sent after
  /// the delete, it would bring the group straight back.
  ///
  /// Queued, as a delete of any conversation is: the screen closes at once and
  /// the group is out of the list; the core is told when it can be.
  Future<void> deleteForMe() async {
    final id = state.conversation?.id;
    if (id == null || state.busy) return;
    await _outboxRepository.deleteOutboxMessagesOfGroup(id, state.numbers);
    await _conversationOutbox.enqueue(ConversationKind.groupMms, id, ConversationOutboxActionType.clear);
    if (!isClosed) emit(state.copyWith(status: GroupMmsConversationStatus.left));
  }

  Future<void> _onChannel(String reason, Future<void> Function(int id, PhoenixChannel channel) request) async {
    final conversationId = state.conversation?.id;
    if (conversationId == null || state.busy) return;

    final channel = _client.getGroupMmsChannel(conversationId);
    if (channel == null || channel.state != PhoenixChannelState.joined) {
      _logger.info('$reason: the group is not connected');
      _submitNotification?.call(const ConversationActionFailedNotification());
      return;
    }

    emit(state.copyWith(busy: true));
    try {
      await request(conversationId, channel);
    } catch (e, s) {
      _logger.warning('$reason failed', e, s);
      _submitNotification?.call(const ConversationActionFailedNotification());
      CrashlyticsUtils.recordError(e, stack: s, reason: 'GroupMmsConversationCubit.$reason');
    } finally {
      if (!isClosed) emit(state.copyWith(busy: false));
    }
  }

  @override
  Future<void> close() {
    _cancelSubs();
    return super.close();
  }

  void _cancelSubs() {
    _eventsSub?.cancel();
    _outboxSub?.cancel();
    _readCursorsSub?.cancel();
  }
}
