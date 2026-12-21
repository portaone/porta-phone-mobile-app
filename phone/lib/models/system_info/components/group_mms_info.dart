import 'package:equatable/equatable.dart';

import 'attachments_info.dart';

/// What the core says about group MMS conversations: whether its SMS provider
/// sends them, and to how many recipients at most.
///
/// A core that predates groups reports nothing, which reads as [none].
class GroupMmsInfo with Equatable {
  const GroupMmsInfo({this.available = false, this.maxRecipients, this.tollFreeSenders = true, this.attachments});

  static const none = GroupMmsInfo();

  final bool available;

  /// The most recipients a new group may have, the sender not counted; null
  /// when groups are not available. A group above it can still arrive from
  /// outside, and then it can only be read.
  final int? maxRecipients;

  /// Whether a toll-free number of the user may start a group or write to one
  /// (`toll_free_senders`). True for a core that does not say: the core still
  /// refuses such a message (`group_mms_toll_free`), and the app only stops
  /// offering what would be refused.
  final bool tollFreeSenders;

  /// What a group message may carry; null when groups carry no files, for
  /// the reasons [SmsInfo.attachments] gives.
  final AttachmentsInfo? attachments;

  /// Whether a new group can be started: a group has at least two recipients,
  /// so a limit below that leaves nothing to offer.
  bool get canStartGroups => available && (maxRecipients ?? 0) >= 2;

  @override
  List<Object?> get props => [available, maxRecipients, tollFreeSenders, attachments];

  @override
  bool get stringify => true;
}
