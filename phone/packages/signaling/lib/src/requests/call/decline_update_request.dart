import '../abstract_requests.dart';

/// Refuses the update of the far end the server forwarded (an `updatingcall`
/// carrying an offer this side cannot take, such as one with no codec it may
/// use); the call stays as it was. [code] is the SIP status the far end gets,
/// 488 when none is given.
class DeclineUpdateRequest extends CallRequest {
  const DeclineUpdateRequest({required super.transaction, required super.line, required super.callId, this.code});

  final int? code;

  @override
  List<Object?> get props => [...super.props, code];

  static const typeValue = 'decline_update';

  factory DeclineUpdateRequest.fromJson(Map<String, dynamic> json) {
    final requestTypeValue = json[Request.typeKey];
    if (requestTypeValue != typeValue) {
      throw ArgumentError.value(requestTypeValue, Request.typeKey, 'Not equal $typeValue');
    }

    return DeclineUpdateRequest(
      transaction: json['transaction'],
      line: json['line'],
      callId: json['call_id'],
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
      if (code != null) 'code': code,
    };
  }
}
