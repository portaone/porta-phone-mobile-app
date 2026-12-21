import 'package:equatable/equatable.dart';

import 'package:webtrit_phone/models/messaging/sms_sender_rules.dart';
import 'package:webtrit_phone/models/system_info/components/attachments_info.dart';

/// Represents the calculated feature flags for the messaging module.
class MessagingConfig extends Equatable {
  const MessagingConfig({
    required this.coreSmsSupport,
    required this.coreChatsSupport,
    required this.tabEnabled,
    required this.groupChatSupport,
    required this.contactInfoVideoCallSupport,
    this.coreGroupMmsSupport = false,
    this.coreGroupMmsAvailable = false,
    this.groupMmsMaxRecipients = 0,
    this.senderRules = SmsSenderRules.any,
    this.chatAttachments,
    this.smsAttachments,
    this.groupMmsAttachments,
  });

  final bool coreSmsSupport;
  final bool coreChatsSupport;
  final bool tabEnabled;
  final bool groupChatSupport;
  final bool contactInfoVideoCallSupport;

  /// Whether the core lets the user start group MMS conversations
  /// (`core.group_mms`: available, and room for two recipients at least).
  final bool coreGroupMmsSupport;

  /// Whether the core has group MMS at all (`core.group_mms.available`),
  /// whether or not a new group can be started.
  final bool coreGroupMmsAvailable;

  /// The most recipients of a new group; meaningful only with [coreGroupMmsSupport].
  final int groupMmsMaxRecipients;

  /// Which of the user's numbers may send an SMS or a group message
  /// (`toll_free_senders` of `core.messaging.sms` and `core.messaging.group_mms`).
  final SmsSenderRules senderRules;

  /// What a chat message may carry and its limits, as system-info gives them
  /// (`core.messaging.chat.attachments`); null when chats carry no files, and
  /// the app then offers no attach control.
  final AttachmentsInfo? chatAttachments;

  /// What an SMS may carry and its limits (`core.messaging.sms.attachments`);
  /// null when an SMS carries no files, as [chatAttachments].
  final AttachmentsInfo? smsAttachments;

  /// What a group message may carry and its limits
  /// (`core.messaging.group_mms.attachments`); null as [chatAttachments].
  final AttachmentsInfo? groupMmsAttachments;

  /// Whether a kind of conversation the core has carries files. Where none
  /// does, the settings of attachments are not shown, so nothing of them is
  /// left for the user to manage.
  bool get carriesAttachments =>
      (coreChatsSupport && chatAttachments != null) ||
      (coreSmsSupport && (smsAttachments != null || groupMmsAttachments != null));

  /// Check if any messaging feature is enabled.
  /// This is used to determine if messaging services should be initialized or can be skipped.
  bool get anyMessagingEnabled => (coreSmsSupport || coreChatsSupport) && tabEnabled;

  /// Check if the SMS messaging feature is enabled and supported by remote system.
  /// This is used to determine if SMS messaging UI components should be displayed or hidden.
  bool get smsPresent => coreSmsSupport && tabEnabled;

  /// Check if the internal messaging feature is enabled and supported by remote system.
  /// This is used to determine if internal messaging UI components should be displayed or hidden.
  bool get chatsPresent => coreChatsSupport && tabEnabled;

  /// Whether group MMS conversations are shown and offered. They live in the
  /// SMS tab, so they need it; without them the app joins no group topics and
  /// "New SMS" takes one recipient, as on a core that predates groups.
  bool get groupMmsPresent => smsPresent && coreGroupMmsSupport;

  @override
  List<Object?> get props => [
    coreSmsSupport,
    coreChatsSupport,
    tabEnabled,
    groupChatSupport,
    contactInfoVideoCallSupport,
    coreGroupMmsSupport,
    coreGroupMmsAvailable,
    groupMmsMaxRecipients,
    senderRules,
    chatAttachments,
    smsAttachments,
    groupMmsAttachments,
  ];
}
