import 'package:equatable/equatable.dart';

/// What the core says about group MMS conversations: whether its SMS provider
/// sends them, and to how many recipients at most.
///
/// A core that predates groups reports nothing, which reads as [none].
class GroupMmsInfo with Equatable {
  const GroupMmsInfo({this.available = false, this.maxRecipients});

  static const none = GroupMmsInfo();

  final bool available;

  /// The most recipients a new group may have, the sender not counted; null
  /// when groups are not available. A group above it can still arrive from
  /// outside, and then it can only be read.
  final int? maxRecipients;

  /// Whether a new group can be started: a group has at least two recipients,
  /// so a limit below that leaves nothing to offer.
  bool get canStartGroups => available && (maxRecipients ?? 0) >= 2;

  @override
  List<Object?> get props => [available, maxRecipients];

  @override
  bool get stringify => true;
}
