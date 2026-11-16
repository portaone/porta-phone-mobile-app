import '../abstract_events.dart';

/// The media server took a `decline_update`: the far end's update was refused
/// with [code] and the call goes on as it was.
class UpdateDeclinedEvent extends CallEvent {
  const UpdateDeclinedEvent({super.transaction, required super.line, required super.callId, this.code});

  static const typeValue = 'update_declined';

  /// The SIP status the update was refused with.
  final int? code;

  @override
  List<Object?> get props => [...super.props, code];

  @override
  Map<String, dynamic> toJson() => {...callBaseJson(typeValue), if (code != null) 'code': code};

  factory UpdateDeclinedEvent.fromJson(Map<String, dynamic> json) {
    final eventTypeValue = json[Event.typeKey];
    if (eventTypeValue != typeValue) {
      throw ArgumentError.value(eventTypeValue, Event.typeKey, 'Not equal $typeValue');
    }

    return UpdateDeclinedEvent(
      transaction: json['transaction'],
      line: json['line'],
      callId: json['call_id'],
      code: json['code'],
    );
  }
}
