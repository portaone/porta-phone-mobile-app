import '../abstract_events.dart';

class RegistrationFailedEvent extends SessionEvent {
  const RegistrationFailedEvent({
    super.transaction,
    required this.code,
    required this.reason,
    this.serviceUnreachable = false,
  });

  final int code;
  final String reason;

  /// The server says the phone service cannot serve the account at all: the registrar gave no
  /// response or could not be reached, or the server cannot get the account's data. [code] is
  /// then the server's own, not an answer of the registrar.
  final bool serviceUnreachable;

  @override
  List<Object?> get props => [...super.props, code, reason, serviceUnreachable];

  static const typeValue = 'registration_failed';

  @override
  Map<String, dynamic> toJson() => {
    ...sessionBaseJson(typeValue),
    'code': code,
    'reason': reason,
    if (serviceUnreachable) 'service_unreachable': true,
  };

  factory RegistrationFailedEvent.fromJson(Map<String, dynamic> json) {
    final eventTypeValue = json[Event.typeKey];
    if (eventTypeValue != typeValue) {
      throw ArgumentError.value(eventTypeValue, Event.typeKey, 'Not equal $typeValue');
    }

    return RegistrationFailedEvent(
      transaction: json['transaction'],
      code: json['code'],
      reason: json['reason'],
      serviceUnreachable: json['service_unreachable'] == true,
    );
  }
}
