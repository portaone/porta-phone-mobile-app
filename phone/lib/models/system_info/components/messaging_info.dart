import 'package:equatable/equatable.dart';

import 'group_mms_info.dart';

/// What the core says about each kind of conversation (`core.messaging`), one
/// object per kind.
///
/// A core that reports nothing reads as [none]: each kind as its own `none`.
class MessagingInfo with Equatable {
  const MessagingInfo({this.groupMms = GroupMmsInfo.none});

  static const none = MessagingInfo();

  /// Whether new group MMS conversations can be started, and with how many
  /// recipients (`core.messaging.group_mms`). [GroupMmsInfo.none] for a core
  /// that does not report it: such a core has no group topics, so the app
  /// joins none.
  final GroupMmsInfo groupMms;

  @override
  List<Object?> get props => [groupMms];

  @override
  bool get stringify => true;
}
