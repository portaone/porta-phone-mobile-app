import '../abstract_events.dart';

/// This client's call on [line] was put into a conference as the far end of
/// the host's call, and the conference has no video room ([video] is false):
/// video sent on that call reaches nobody, and the `conference_video_*`
/// requests are refused with `video_disabled`. [host] is the host's display
/// name, `null` when the PBX gave none.
///
/// Said once, when the call joins. After a reconnect the handshake says it again
/// (`StateHandshake.conferenceGuest`); it ends with [ConferenceLeftEvent].
class ConferenceJoinedEvent extends SessionEvent {
  const ConferenceJoinedEvent({
    super.transaction,
    required this.room,
    required this.line,
    this.host,
    this.video = false,
  });

  final int room;
  final int line;
  final String? host;
  final bool video;

  @override
  List<Object?> get props => [...super.props, room, line, host, video];

  static const typeValue = 'conference_joined';

  @override
  Map<String, dynamic> toJson() => {
    ...sessionBaseJson(typeValue),
    'room': room,
    'line': line,
    if (host != null) 'host': host,
    'video': video,
  };

  factory ConferenceJoinedEvent.fromJson(Map<String, dynamic> json) {
    final eventTypeValue = json[Event.typeKey];
    if (eventTypeValue != typeValue) {
      throw ArgumentError.value(eventTypeValue, Event.typeKey, 'Not equal $typeValue');
    }

    return ConferenceJoinedEvent(
      transaction: json['transaction'],
      room: json['room'] as int,
      line: json['line'] as int,
      host: json['host'] as String?,
      video: json['video'] == true,
    );
  }
}

/// The call on [line] is no longer in the conference [room] that
/// [ConferenceJoinedEvent] told of: the conference ended, the call was taken
/// out of it, or the call itself ended.
class ConferenceLeftEvent extends SessionEvent {
  const ConferenceLeftEvent({super.transaction, required this.room, required this.line});

  final int room;
  final int line;

  @override
  List<Object?> get props => [...super.props, room, line];

  static const typeValue = 'conference_left';

  @override
  Map<String, dynamic> toJson() => {...sessionBaseJson(typeValue), 'room': room, 'line': line};

  factory ConferenceLeftEvent.fromJson(Map<String, dynamic> json) {
    final eventTypeValue = json[Event.typeKey];
    if (eventTypeValue != typeValue) {
      throw ArgumentError.value(eventTypeValue, Event.typeKey, 'Not equal $typeValue');
    }

    return ConferenceLeftEvent(transaction: json['transaction'], room: json['room'] as int, line: json['line'] as int);
  }
}
