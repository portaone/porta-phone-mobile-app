import 'package:equatable/equatable.dart';

/// The conference this client's call is in as the far end of somebody else's, as the `state`
/// handshake gives it on every attach (`conference_guest`): the invitation
/// `conference_video_invite` ([video] true) or `conference_joined` ([video] false) told of, as it
/// stands. [line] is this client's own line. Absent when the call is in none, so what a
/// reconnecting client knew from those events is replaced by this.
class ConferenceGuestInfo extends Equatable {
  const ConferenceGuestInfo({required this.room, required this.line, this.host, required this.video});

  final int room;
  final int line;
  final String? host;
  final bool video;

  @override
  List<Object?> get props => [room, line, host, video];

  factory ConferenceGuestInfo.fromJson(Map<String, dynamic> json) => ConferenceGuestInfo(
    room: json['room'] as int,
    line: json['line'] as int,
    host: json['host'] as String?,
    video: json['video'] == true,
  );
}
