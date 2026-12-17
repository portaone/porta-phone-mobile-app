import 'package:equatable/equatable.dart';

import 'package:webtrit_phone/utils/string_phone_utils.dart';

/// Which of the user's own numbers a text may go from, by what the core says
/// in system-info (`toll_free_senders` of `core.messaging.sms` and of `core.messaging.group_mms`).
///
/// A number the core does not let send is not offered as a sender and its
/// conversations take no reply; the core refuses such a message anyway
/// (`sms_toll_free`, `group_mms_toll_free`), this only spares the user the try.
class SmsSenderRules with Equatable {
  const SmsSenderRules({this.smsTollFree = true, this.groupMmsTollFree = true});

  /// Every number may send: what a core that says nothing means.
  static const any = SmsSenderRules();

  /// Whether a toll-free number may send a one-to-one SMS.
  final bool smsTollFree;

  /// Whether a toll-free number may start a group or write to one.
  final bool groupMmsTollFree;

  /// Whether [number], one of the user's own, may send a one-to-one SMS.
  bool canSendSms(String number) => smsTollFree || !number.isTollFreePhone;

  /// Whether [number], one of the user's own, may start a group or write to one.
  bool canSendGroupMms(String number) => groupMmsTollFree || !number.isTollFreePhone;

  /// Whether some number may be kept from groups, so that the user's numbers
  /// have to be looked at before a group is offered.
  bool get restrictsGroupMms => !groupMmsTollFree;

  @override
  List<Object?> get props => [smsTollFree, groupMmsTollFree];

  @override
  bool get stringify => true;
}
