import 'package:material_ui/material_ui.dart' hide Notification;

import 'package:webtrit_phone/app/notifications/models/notification.dart';
import 'package:webtrit_phone/l10n/l10n.dart';

/// What messaging says to the user through the notifications channel.
sealed class MessagingNotification extends MessageNotification {
  const MessagingNotification();
}

/// A request on a conversation of any kind - a chat, an SMS or a group MMS
/// conversation; muting or unmuting it - that did not go through: the
/// messaging connection is down, or the core did not answer it. Said, because
/// the control the user touched otherwise looks as if it did nothing.
final class ConversationActionFailedNotification extends MessagingNotification {
  const ConversationActionFailedNotification();

  @override
  String l10n(BuildContext context) => context.l10n.messaging_Conversation_actionFailed;
}
