import '../abstract_requests.dart';

class DeclineRequest extends CallRequest {
  const DeclineRequest({
    required super.transaction,
    required super.line,
    required super.callId,
    this.referId,
    this.code,
  });

  static const typeValue = 'decline';
  final String? referId;

  /// The SIP status the far end is refused with, such as 488 for an offer
  /// with no codec this side may use; null leaves it to the server (Janus
  /// sends 603 Decline).
  final int? code;

  @override
  List<Object?> get props => [...super.props, referId, code];

  factory DeclineRequest.fromJson(Map<String, dynamic> json) {
    final requestTypeValue = json[Request.typeKey];
    if (requestTypeValue != typeValue) {
      throw ArgumentError.value(requestTypeValue, Request.typeKey, 'Not equal $typeValue');
    }

    return DeclineRequest(
      transaction: json['transaction'],
      line: json['line'],
      callId: json['call_id'],
      referId: json['refer_id'],
      code: json['code'],
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      Request.typeKey: typeValue,
      'transaction': transaction,
      'line': line,
      'call_id': callId,
      'refer_id': referId,
      if (code != null) 'code': code,
    };
  }
}
