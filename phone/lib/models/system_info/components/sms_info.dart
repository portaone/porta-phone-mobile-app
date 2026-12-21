import 'package:equatable/equatable.dart';

/// What the core says about one-to-one SMS beyond whether it has them at all,
/// which the adapter's supported features tell.
///
/// A core that reports nothing reads as [none]: everything allowed, as before.
class SmsInfo with Equatable {
  const SmsInfo({this.tollFreeSenders = true});

  static const none = SmsInfo();

  /// Whether a toll-free number of the user may send SMS (`toll_free_senders`).
  /// True for a core that does not say: the core still refuses such a message
  /// (`sms_toll_free`), and the app only stops offering what would be refused.
  final bool tollFreeSenders;

  @override
  List<Object?> get props => [tollFreeSenders];

  @override
  bool get stringify => true;
}
