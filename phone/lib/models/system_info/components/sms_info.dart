import 'package:equatable/equatable.dart';

import 'attachments_info.dart';

/// What the core says about one-to-one SMS beyond whether it has them at all,
/// which the adapter's supported features tell.
///
/// A core that reports nothing reads as [none]: everything allowed, as before.
class SmsInfo with Equatable {
  const SmsInfo({this.tollFreeSenders = true, this.attachments});

  static const none = SmsInfo();

  /// Whether a toll-free number of the user may send SMS (`toll_free_senders`).
  /// True for a core that does not say: the core still refuses such a message
  /// (`sms_toll_free`), and the app only stops offering what would be refused.
  final bool tollFreeSenders;

  /// What an SMS may carry; null when it carries no files: the instance has
  /// no file store, its SMS provider sends no MMS, or the core predates
  /// attachments.
  final AttachmentsInfo? attachments;

  @override
  List<Object?> get props => [tollFreeSenders, attachments];

  @override
  bool get stringify => true;
}
