import '../models/models.dart';
import 'active_call_extension.dart';

extension InvitedParticipantName on InvitedParticipant {
  /// The name a participant of somebody else's room is shown by, on its row and on its tile alike,
  /// in the order an ordinary call names its far end: this client's contact first, then the name
  /// the room gives; without either, the name of this client's call with the host ([hostCall]) for
  /// the host, the number for anybody else, and the feed when the room gives no number.
  String nameWith(ActiveCall hostCall) =>
      contact?.maybeName ?? name ?? (host ? hostCall.nameOrNumber : number ?? '$feed');
}
