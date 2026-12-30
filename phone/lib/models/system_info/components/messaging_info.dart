import 'package:equatable/equatable.dart';

import 'chat_messaging_info.dart';
import 'group_mms_info.dart';
import 'sms_info.dart';

/// What the core says about each kind of conversation (`core.messaging`), one
/// object per kind.
///
/// A core that reports nothing reads as [none]: each kind as its own `none`.
class MessagingInfo with Equatable {
  const MessagingInfo({this.chat = ChatMessagingInfo.none, this.sms = SmsInfo.none, this.groupMms = GroupMmsInfo.none});

  static const none = MessagingInfo();

  /// What a chat offers (`core.messaging.chat`). [ChatMessagingInfo.none] for
  /// a core that does not report it: no attachments in chats.
  final ChatMessagingInfo chat;

  /// What a one-to-one SMS may be sent from (`core.messaging.sms`).
  /// [SmsInfo.none] for a core that does not report it, which allows every
  /// number of the user.
  final SmsInfo sms;

  /// Whether new group MMS conversations can be started, and with how many
  /// recipients (`core.messaging.group_mms`). [GroupMmsInfo.none] for a core
  /// that does not report it: such a core has no group topics, so the app
  /// joins none.
  final GroupMmsInfo groupMms;

  @override
  List<Object?> get props => [chat, sms, groupMms];

  @override
  bool get stringify => true;
}
