import '../abstract_events.dart';

class HangupEvent extends CallEvent {
  const HangupEvent({
    super.transaction,
    required super.line,
    required super.callId,
    required this.code,
    required this.reason,
    this.cause,
  });

  final int code;
  final String reason;

  /// Why the server refused the call, when it can tell: a name from an open set
  /// (`payment_required`, `destination_not_covered`, more may follow), so a name this client
  /// does not know is expected and means "no reason given". Null when the server names none.
  final String? cause;

  @override
  List<Object?> get props => [...super.props, code, reason, cause];

  static const typeValue = 'hangup';

  @override
  Map<String, dynamic> toJson() => {...callBaseJson(typeValue), 'code': code, 'reason': reason, 'cause': ?cause};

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
      cause: json['cause'] as String?,
    );
  }
}
