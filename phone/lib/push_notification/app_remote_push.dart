import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

sealed class AppRemotePush {
  AppRemotePush(this.id, {this.title, this.body});

  String id;
  String? title;
  String? body;

  factory AppRemotePush.fromFCM(RemoteMessage message) {
    // TODO: add a discriminator on the backend side to avoid implicit content recognition
    final data = message.data;
    if (data.containsKey(CallDataConst.callId)) {
      return PendingCallPush.fromFCM(message);
    }
    if (data.containsKey('chat_id')) {
      return ChatsMessagePush.fromFCM(message);
    }
    if (data.containsKey(GroupMmsMessagePush.conversationIdKey)) {
      return GroupMmsMessagePush.fromFCM(message);
    }
    if (data.containsKey('sms_conversation_id')) {
      return SmsMessagePush.fromFCM(message);
    }
    if (data.containsKey('notification_id')) {
      return SystemNotificationPush.fromFCM(message);
    }
    if (data.containsKey('voicemail_id')) {
      return VoicemailPush.fromFCM(message);
    }
    if (data.containsKey(PushTestPush.nonceKey)) {
      return PushTestPush.fromFCM(message);
    }
    return UnknownPush.fromFCM(message);
  }
}

/// The invisible push the backend sends on request, for checking that pushes
/// reach this device. Carries only the [nonce] of the request it answers and
/// is never shown.
final class PushTestPush extends AppRemotePush {
  PushTestPush(super.id, this.nonce);

  static const nonceKey = 'push_test_id';

  final String nonce;

  factory PushTestPush.fromFCM(RemoteMessage message) {
    return PushTestPush(message.messageId ?? '_', message.data[nonceKey] as String);
  }

  @override
  String toString() => 'PushTestPush{id: $id, nonce: $nonce}';
}

final class PendingCallPush extends AppRemotePush {
  PendingCallPush(super.id, this.call);
  final PendingCall call;

  factory PendingCallPush.fromFCM(RemoteMessage message) {
    return PendingCallPush(
      message.messageId!,
      // TODO: refactor callkeep PendingCall structure and CallHandle serialization to avoid mess with handleValue
      PendingCall.fromMap({...message.data, 'number': message.data[CallDataConst.handleValue]}),
    );
  }

  @override
  String toString() {
    return 'PendingCallPush{id: $id, title: $title, body: $body, call: $call}';
  }
}

abstract class MessagePush extends AppRemotePush {
  MessagePush(super.id, this.messageId, this.conversationId, {super.title, super.body});
  final int messageId;
  final int conversationId;
}

final class ChatsMessagePush extends MessagePush {
  ChatsMessagePush(
    super.id,
    super.messageId,
    super.conversationId, {
    super.title,
    super.body,
    this.chatType,
    this.senderId,
  });

  final String? chatType;
  final String? senderId;

  factory ChatsMessagePush.fromFCM(RemoteMessage message) {
    return ChatsMessagePush(
      message.messageId!,
      int.parse(message.data['chat_message_id']),
      int.parse(message.data['chat_id']),
      title: message.notification?.title,
      body: message.notification?.body,
      chatType: message.data['chat_type'],
      senderId: message.data['chat_message_sender_id'],
    );
  }

  @override
  String toString() {
    return 'ChatsPush{id: $id, title: $title, body: $body chatType: $chatType, senderId: $senderId}';
  }
}

final class SmsMessagePush extends MessagePush {
  SmsMessagePush(
    super.id,
    super.messageId,
    super.conversationId, {
    super.title,
    super.body,
    this.from,
    this.to,
    this.externalId,
  });

  final String? from;
  final String? to;
  final String? externalId;

  factory SmsMessagePush.fromFCM(RemoteMessage message) {
    return SmsMessagePush(
      message.messageId!,
      int.parse(message.data['sms_message_id']),
      int.parse(message.data['sms_conversation_id']),
      title: message.notification?.title,
      body: message.notification?.body,
      from: message.data['sms_message_from_phone_number'],
      to: message.data['sms_message_to_phone_number'],
      externalId: message.data['sms_message_external_id'],
    );
  }

  @override
  String toString() {
    return 'SmsPush{id: $id, title: $title, body: $body from: $from, to: $to, externalId: $externalId}';
  }
}

/// A new message of a group MMS conversation from someone else. The core
/// builds the title (the other numbers) and the body (sender and text).
final class GroupMmsMessagePush extends MessagePush {
  GroupMmsMessagePush(super.id, super.messageId, super.conversationId, {super.title, super.body, this.from});

  static const conversationIdKey = 'group_mms_conversation_id';

  /// The sender's number.
  final String? from;

  factory GroupMmsMessagePush.fromFCM(RemoteMessage message) {
    return GroupMmsMessagePush(
      message.messageId ?? '_',
      int.parse(message.data['group_mms_message_id'].toString()),
      int.parse(message.data[conversationIdKey].toString()),
      title: message.notification?.title,
      body: message.notification?.body,
      from: message.data['group_mms_message_from_phone_number'],
    );
  }

  @override
  String toString() {
    return 'GroupMmsMessagePush{id: $id, title: $title, body: $body, from: $from}';
  }
}

final class SystemNotificationPush extends AppRemotePush {
  SystemNotificationPush(super.id, this.notificationId, this.notificationType, {super.title, super.body});
  final int notificationId;
  final String? notificationType;

  factory SystemNotificationPush.fromFCM(RemoteMessage message) {
    return SystemNotificationPush(
      message.messageId ?? '_',
      int.parse(message.data['notification_id']),
      message.data['notification_type'],
      title: message.notification?.title,
      body: message.notification?.body,
    );
  }

  @override
  String toString() {
    return 'SystemNotificationPush{id: $id, title: $title, body: $body}';
  }
}

/// A new message in the mailbox: Core sends it when the PBX reports that
/// messages are waiting and the mailbox holds one the person was not told of.
final class VoicemailPush extends AppRemotePush {
  VoicemailPush(super.id, this.voicemailId, {super.title, super.body, this.voicemailType});

  /// The id of the message in the mailbox, as the voicemail endpoints name it.
  final String voicemailId;

  /// `voice` or `fax`.
  final String? voicemailType;

  factory VoicemailPush.fromFCM(RemoteMessage message) {
    return VoicemailPush(
      message.messageId ?? '_',
      message.data['voicemail_id'].toString(),
      title: message.notification?.title,
      body: message.notification?.body,
      voicemailType: message.data['voicemail_type'],
    );
  }

  @override
  String toString() {
    return 'VoicemailPush{id: $id, title: $title, body: $body, voicemailId: $voicemailId, voicemailType: $voicemailType}';
  }
}

final class UnknownPush extends AppRemotePush {
  UnknownPush(super.id, {super.title, super.body});

  factory UnknownPush.fromFCM(RemoteMessage message) {
    return UnknownPush(message.messageId ?? '_', title: message.notification?.title, body: message.notification?.body);
  }

  @override
  String toString() {
    return 'UnknownPush{id: $id, title: $title, body: $body}';
  }
}
