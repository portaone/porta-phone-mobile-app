// ignore_for_file: unused_element
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/app/constants.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/push_notification/push_notifications.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

final _logger = Logger('MessagingNotificationsService');

class MessagingPushService {
  MessagingPushService(
    this.userId,
    this.chatsRepository,
    this.smsRepository,
    this.groupMmsRepository,
    this.contactsRepository,
    this.remotePushRepository,
    this.localPushRepository,
    this.activeMessagePushsRepository,
    this.mainScreenRouteStateRepository,
    this.mainShellRouteStateRepository,
    this.openChatList,
    this.openChat,
    this.openConversation,
    this.openSmsConversation,
    this.openGroupMmsConversation,
  );

  final String userId;
  final ChatsRepository chatsRepository;
  final SmsRepository smsRepository;
  final GroupMmsRepository groupMmsRepository;
  final ContactsRepository contactsRepository;
  final RemotePushRepository remotePushRepository;
  final LocalPushRepository localPushRepository;
  final ActiveMessagePushsRepository activeMessagePushsRepository;
  final MainScreenRouteStateRepository mainScreenRouteStateRepository;
  final MainShellRouteStateRepository mainShellRouteStateRepository;

  final Function openChatList;
  final Function(int chatId) openChat;
  final Function(String participantId) openConversation;
  final Function(String firstNumber, String secondNumber) openSmsConversation;

  /// A core without groups sends no group pushes, so nothing reaches this
  /// there.
  final void Function(int conversationId) openGroupMmsConversation;

  final List<StreamSubscription> _subs = [];

  void init() async {
    _logger.info('Initialising...');
    _subs.add(chatsRepository.eventBus.listen(_handleMessagingChatsEvents));
    _subs.add(smsRepository.eventBus.listen(_handleMessagingSmsEvents));
    // Without groups their tables are empty, and so is this stream.
    _subs.add(groupMmsRepository.eventBus.listen(_handleGroupMmsEvents));
    _subs.add(localPushRepository.messagingActions.listen(_localActionHandler));
    _subs.add(remotePushRepository.messagingOpenedPushs.listen(_handleOpenedPush));
    _subs.add(remotePushRepository.messagingForegroundPushs.listen(_handleForegroundPush));
  }

  Future<void> _handleMessagingChatsEvents(ChatsEvent e) async {
    final notifications = await activeMessagePushsRepository.getAllByConversation(ConversationKind.chat, e.chatId);

    // Dismiss notifications if message was deleted
    if (e is ChatMessageUpdate && e.message.deletedAt != null) {
      final notification = notifications.firstWhereOrNull((n) => n.messageId == e.message.id);
      if (notification != null) {
        await activeMessagePushsRepository.deleteByMessage(ConversationKind.chat, e.message.id);
        await _dismissByContent(notification.title, notification.body);
      }
    }

    // Dismiss all notifications if chat was removed
    if (e is ChatRemove) {
      await activeMessagePushsRepository.deleteByConversation(ConversationKind.chat, e.chatId);
      for (final notification in notifications) {
        await _dismissByContent(notification.title, notification.body);
      }
    }

    // Dismiss notifications if user readed all messages in given chat
    // independant of from what device he did it
    if (e is ChatReadCursorUpdate && e.cursor.userId == userId) {
      await activeMessagePushsRepository.deleteByConversation(ConversationKind.chat, e.chatId);
      for (final notification in notifications) {
        await _dismissByContent(notification.title, notification.body);
      }
    }
  }

  Future<void> _handleMessagingSmsEvents(SmsEvent e) async {
    final notifications = await activeMessagePushsRepository.getAllByConversation(
      ConversationKind.sms,
      e.conversationId,
    );

    // Dismiss notifications if message was deleted
    if (e is SmsMessageUpdate && e.message.deletedAt != null) {
      final notification = notifications.firstWhereOrNull((n) => n.messageId == e.message.id);
      if (notification != null) {
        await activeMessagePushsRepository.deleteByMessage(ConversationKind.sms, e.message.id);
        await _dismissByContent(notification.title, notification.body);
      }
    }

    // Dismiss all notifications if conversation was removed
    if (e is SmsConversationRemove) {
      await activeMessagePushsRepository.deleteByConversation(ConversationKind.sms, e.conversationId);
      for (final notification in notifications) {
        await _dismissByContent(notification.title, notification.body);
      }
    }

    // Dismiss notifications if user readed all messages in given conversation
    // independant of from what device he did it
    if (e is SmsReadCursorUpdate && e.cursor.userId == userId) {
      await activeMessagePushsRepository.deleteByConversation(ConversationKind.sms, e.conversationId);
      for (final notification in notifications) {
        await _dismissByContent(notification.title, notification.body);
      }
    }
  }

  Future<void> _handleGroupMmsEvents(GroupMmsEvent e) async {
    final notifications = await activeMessagePushsRepository.getAllByConversation(
      ConversationKind.groupMms,
      e.conversationId,
    );

    // The conversation went for this user - deleted here or on another device -
    // or they read it somewhere: its notifications say nothing new any more.
    // By the user id alone: where tenants share chats the cursor's tenant is
    // the group's, which this service does not know (see userReadUntil).
    final readHere = e is GroupMmsReadCursorUpdate && e.cursor.userId == userId;
    if (e is GroupMmsConversationRemove || e is GroupMmsConversationCleared || readHere) {
      await activeMessagePushsRepository.deleteByConversation(ConversationKind.groupMms, e.conversationId);
      for (final notification in notifications) {
        await _dismissByContent(notification.title, notification.body);
      }
    }
  }

  Future<void> _localActionHandler(AppLocalPushAction action) async {
    _logger.info('onActionReceivedMethod');
    try {
      final chatId = int.tryParse(action.payload['chatId'] ?? '');
      if (chatId != null) await _routeToChat(chatId);

      final conversationId = int.tryParse(action.payload['smsConversationId'] ?? '');
      if (conversationId != null) await _routeToSmsConversation(conversationId);

      final groupId = int.tryParse(action.payload['groupMmsConversationId'] ?? '');
      if (groupId != null) await _routeToGroupMmsConversation(groupId);

      _logger.info('Action handle result: chatId - $chatId, conversationId- $conversationId');
    } on Exception catch (e) {
      _logger.severe('Error handling notification action: $e');
    }
  }

  Future<void> _handleForegroundPush(AppRemotePush notification) async {
    _logger.info('onMessageReceivedMethod');
    try {
      if (notification.title == null || notification.body == null) return;

      if (notification is ChatsMessagePush) {
        final chat = await _tryGetChat(notification.conversationId);
        if (chat != null && _shouldSkipChatPush(chat)) return;
        if (await _isChatMuted(notification.conversationId)) return;

        final localPush = AppLocalPush(
          ActiveMessagePush.localPushId(ConversationKind.chat, notification.messageId),
          notification.title!,
          notification.body!,
          payload: {'source': kLocalPushSourceMessaging, 'chatId': notification.conversationId.toString()},
        );
        localPushRepository.displayPush(localPush);

        final activeMessagePush = ActiveMessagePush(
          notificationId: notification.id,
          kind: ConversationKind.chat,
          messageId: notification.messageId,
          conversationId: notification.conversationId,
          title: notification.title!,
          body: notification.body!,
          time: DateTime.now(),
        );
        activeMessagePushsRepository.set(activeMessagePush);
      }

      if (notification is SmsMessagePush) {
        final conversation = await _tryGetSmsConversation(notification.conversationId);
        if (conversation != null && _shouldSkipSmsPush(conversation)) return;
        if (await _isSmsConversationMuted(notification.conversationId)) return;

        final localPush = AppLocalPush(
          ActiveMessagePush.localPushId(ConversationKind.sms, notification.messageId),
          notification.title!,
          notification.body!,
          payload: {'source': kLocalPushSourceMessaging, 'smsConversationId': notification.conversationId.toString()},
        );
        localPushRepository.displayPush(localPush);

        final activeMessagePush = ActiveMessagePush(
          notificationId: notification.id,
          kind: ConversationKind.sms,
          messageId: notification.messageId,
          conversationId: notification.conversationId,
          title: notification.title!,
          body: notification.body!,
          time: DateTime.now(),
        );

        activeMessagePushsRepository.set(activeMessagePush);
      }

      if (notification is GroupMmsMessagePush) {
        final group = await groupMmsRepository.getConversation(notification.conversationId);
        final open = mainShellRouteStateRepository.isGroupMmsConversationScreenActive(
          notification.conversationId,
          numbers: group?.phoneNumbers ?? const [],
        );
        if (open) return;
        if (await _isGroupMmsConversationMuted(notification.conversationId)) return;

        final localPush = AppLocalPush(
          ActiveMessagePush.localPushId(ConversationKind.groupMms, notification.messageId),
          notification.title!,
          notification.body!,
          payload: {
            'source': kLocalPushSourceMessaging,
            'groupMmsConversationId': notification.conversationId.toString(),
          },
        );
        localPushRepository.displayPush(localPush);

        activeMessagePushsRepository.set(
          ActiveMessagePush(
            notificationId: notification.id,
            kind: ConversationKind.groupMms,
            messageId: notification.messageId,
            conversationId: notification.conversationId,
            title: notification.title!,
            body: notification.body!,
            time: DateTime.now(),
          ),
        );
      }
    } on Exception catch (e) {
      _logger.severe('Error handling foreground remote message: $e');
    }
  }

  Future<void> _handleOpenedPush(AppRemotePush notification) async {
    _logger.info('onMessageReceivedMethod');
    try {
      if (notification is ChatsMessagePush) await _routeToChat(notification.conversationId);
      if (notification is SmsMessagePush) await _routeToSmsConversation(notification.conversationId);
      if (notification is GroupMmsMessagePush) await _routeToGroupMmsConversation(notification.conversationId);
    } on Exception catch (e) {
      _logger.severe('Error handling foreground remote message: $e');
    }
  }

  Future<void> _routeToChat(int chatId) async {
    final chat = await _tryGetChat(chatId);
    _logger.info('Found chat: $chat');

    if (chat == null) return openChatList();

    if (chat.type == ChatType.group) {
      _logger.info('Opening chat $chatId');
      return openChat(chatId);
    }

    if (chat.type == ChatType.direct) {
      final participant = chat.members.firstWhere((m) => m.userId != userId);
      _logger.info('Opening conversation with $participant');
      return openConversation(participant.userId);
    }
  }

  Future<void> _routeToSmsConversation(int conversationId) async {
    final conversation = await _tryGetSmsConversation(conversationId);
    _logger.info('Found sms conversation: $conversation');

    if (conversation == null) return openChatList();
    final firstNumber = conversation.firstPhoneNumber;
    final secondNumber = conversation.secondPhoneNumber;

    _logger.info('Opening sms conversation with $firstNumber and $secondNumber');
    openSmsConversation(firstNumber, secondNumber);
  }

  /// Opens the group, or the list when it is not on this device yet, as for
  /// chats and SMS.
  Future<void> _routeToGroupMmsConversation(int conversationId) async {
    final group = await groupMmsRepository.getConversation(conversationId);
    _logger.fine('Found group mms conversation: $group');

    if (group == null) return openChatList();

    _logger.info('Opening group mms conversation $conversationId');
    openGroupMmsConversation(conversationId);
  }

  /// The core sends no push for a muted conversation, so in the ordinary case
  /// this never answers true. It is the window that matters: a mute made on
  /// another device reaches this one as an event, and a push already on its
  /// way when the mute was set still lands here. Read from storage rather
  /// than from a cubit - this service lives outside the widget tree.
  Future<bool> _isChatMuted(int chatId) async {
    final settings = await chatsRepository.getChatUserSettings(chatId);
    final muted = settings.mute.isActiveAt(clock.now());
    if (muted) _logger.info('Chat $chatId is muted, skipping the push');
    return muted;
  }

  Future<bool> _isSmsConversationMuted(int conversationId) async {
    final settings = await smsRepository.getConversationUserSettings(conversationId);
    final muted = settings.mute.isActiveAt(clock.now());
    if (muted) _logger.info('Sms conversation $conversationId is muted, skipping the push');
    return muted;
  }

  Future<bool> _isGroupMmsConversationMuted(int conversationId) async {
    final settings = await groupMmsRepository.getConversationUserSettings(conversationId);
    final muted = settings.mute.isActiveAt(clock.now());
    if (muted) _logger.info('Group mms conversation $conversationId is muted, skipping the push');
    return muted;
  }

  bool _shouldSkipChatPush(Chat chat) {
    final chatType = chat.type;
    final chatId = chat.id;
    _logger.info('_shouldSkipChatPush chat: $chatId type: $chatType');

    String? participantId;
    if (chatType == ChatType.direct) {
      participantId = chat.members.firstWhere((m) => m.userId != userId).userId;
    }

    final chatScreenActive = mainShellRouteStateRepository.isChatConversationScreenActive(chatId, participantId);
    _logger.info('chatScreenActive: $chatScreenActive');
    if (chatScreenActive) return true;

    return false;
  }

  bool _shouldSkipSmsPush(SmsConversation conversation) {
    final firstNumber = conversation.firstPhoneNumber;
    final secondNumber = conversation.secondPhoneNumber;
    _logger.info('_shouldSkipSmsPush firstNumber: $firstNumber second: $secondNumber');

    final smsConversationScreenActive = mainShellRouteStateRepository.isSmsConversationScreenActive(
      firstNumber,
      secondNumber,
    );
    _logger.info('smsConversationScreen: $smsConversationScreenActive');
    if (smsConversationScreenActive) return true;

    return false;
  }

  Future _dismissById(int messageId) async {
    await localPushRepository.dissmissById(messageId);
  }

  Future _dismissByContent(String title, String body) async {
    await localPushRepository.dismissByContent(title, body);
  }

  Future<Chat?> _tryGetChat(int chatId) async {
    try {
      return await chatsRepository.getChat(chatId);
    } catch (e) {
      _logger.severe('Error getting chat for message $chatId: $e');
    }
    return null;
  }

  Future<SmsConversation?> _tryGetSmsConversation(int conversationId) async {
    try {
      return await smsRepository.getConversation(conversationId);
    } catch (e) {
      _logger.severe('Error getting sms conversation $conversationId');
    }
    return null;
  }

  Future<void> dispose() async {
    _logger.info('Disposing...');
    // ignore: avoid_function_literals_in_foreach_calls
    _subs.forEach((sub) => sub.cancel());
  }
}
