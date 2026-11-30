import '../abstract_events.dart';

class HangupEvent extends CallEvent {
  const HangupEvent({
    super.transaction,
    required super.line,
    required super.callId,
    required this.code,
    required this.reason,
    this.serviceUnreachable = false,
  });

  final int code;
  final String reason;

  /// The server says the phone service never took the call: the SIP proxy gave no response at
  /// all, or could not be reached. [code] is then the server's own SIP stack's, not an answer
  /// of the network.
  final bool serviceUnreachable;

  @override
  List<Object?> get props => [...super.props, code, reason, serviceUnreachable];

  static const typeValue = 'hangup';

  @override
  Map<String, dynamic> toJson() => {
    ...callBaseJson(typeValue),
    'code': code,
    'reason': reason,
    if (serviceUnreachable) 'service_unreachable': true,
  };

  factory HangupEvent.fromJson(Map<String, dynamic> json) {
    final eventTypeValue = json[Event.typeKey];
    if (eventTypeValue != typeValue) {
      throw ArgumentError.value(eventTypeValue, Event.typeKey, 'Not equal $typeValue');
    }

    return HangupEvent(
      transaction: json['transaction'],
      line: json['line'],
      callId: json['call_id'],
      code: json['code'],
      reason: json['reason'],
      serviceUnreachable: json['service_unreachable'] == true,
    );
  }
}
