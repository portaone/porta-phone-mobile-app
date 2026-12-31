import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/push_notification/push_notifications.dart';

extension MessagePushKind on MessagePush {
  /// The kind of conversation the push is of.
  ConversationKind get kind => switch (this) {
    ChatsMessagePush() => ConversationKind.chat,
    SmsMessagePush() => ConversationKind.sms,
    GroupMmsMessagePush() => ConversationKind.groupMms,
    _ => throw UnsupportedError('A message push of no known kind: $runtimeType'),
  };
}
