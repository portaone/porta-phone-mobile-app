import 'package:equatable/equatable.dart';

/// The SIP codes this deployment's switch answers a refused outgoing call with, per reason - an
/// agreement with the operator, who sets the same codes in PortaSIP (voice service policy,
/// `sip.response_code_overrides`). `0` turns a reason off. See
/// `docs/features/call_reject_codes.md`.
class CallRejectCodesConfig extends Equatable {
  const CallRejectCodesConfig({this.paymentRequired = 402, this.destinationNotCovered = 499});

  /// The code of a call refused for want of funds.
  final int paymentRequired;

  /// The code of a call to a number the tariff has no rate for.
  final int destinationNotCovered;

  @override
  List<Object?> get props => [paymentRequired, destinationNotCovered];
}
