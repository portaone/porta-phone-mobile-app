import '../abstract_events.dart';

class IncomingCallEvent extends CallEvent {
  const IncomingCallEvent({
    super.transaction,
    required super.line,
    required super.callId,
    this.offeredAt,
    required this.callee,
    required this.caller,
    this.callerDisplayName,
    this.referredBy,
    this.replaceCallId,
    this.isFocus,
    this.jsep,
  });

  /// The server's identity of this offer: when it received the offer, in milliseconds since the
  /// epoch by its own clock. The same value comes with the push of the offer and stays in the
  /// call's log of a handshake, so a late copy of an offer can be told from a new offer of the
  /// same call id. It is not a time to compare with this device's clock. Null from a server
  /// that does not send it.
  final int? offeredAt;

  final String callee;
  final String caller;
  final String? callerDisplayName;
  final String? referredBy;
  final String? replaceCallId;
  final bool? isFocus;
  final Map<String, dynamic>? jsep;

  @override
  List<Object?> get props => [
    ...super.props,
    offeredAt,
    callee,
    caller,
    callerDisplayName,
    referredBy,
    replaceCallId,
    isFocus,
    jsep,
  ];

  static const typeValue = 'incoming_call';

  @override
  Map<String, dynamic> toJson() => {
    ...callBaseJson(typeValue),
    if (offeredAt != null) 'offered_at': offeredAt,
    'callee': callee,
    'caller': caller,
    if (callerDisplayName != null) 'caller_display_name': callerDisplayName,
    if (referredBy != null) 'referred_by': referredBy,
    if (replaceCallId != null) 'replace_call_id': replaceCallId,
    if (isFocus != null) 'is_focus': isFocus,
    if (jsep != null) 'jsep': jsep,
  };

  factory IncomingCallEvent.fromJson(Map<String, dynamic> json) {
    final eventTypeValue = json[Event.typeKey];
    if (eventTypeValue != typeValue) {
      throw ArgumentError.value(eventTypeValue, Event.typeKey, 'Not equal $typeValue');
    }

    return IncomingCallEvent(
      transaction: json['transaction'],
      line: json['line'],
      callId: json['call_id'],
      // Read leniently: a value of another type must not cost the connection, and without
      // the identity the call is only handled as it was before the server sent one.
      offeredAt: switch (json['offered_at']) {
        final int value => value,
        _ => null,
      },
      callee: json['callee'],
      caller: json['caller'],
      callerDisplayName: json['caller_display_name'],
      referredBy: json['referred_by'],
      replaceCallId: json['replace_call_id'],
      isFocus: json['is_focus'],
      jsep: json['jsep'],
    );
  }
}
