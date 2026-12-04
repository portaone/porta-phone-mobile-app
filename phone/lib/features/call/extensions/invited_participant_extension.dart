import '../models/models.dart';
import 'active_call_extension.dart';

extension InvitedParticipantName on InvitedParticipant {
  /// The name a participant of somebody else's room is shown by, on its row and on its tile alike:
  /// the room's, else - for the host - the name of this client's call with him ([hostCall]), else
  /// the feed.
  String nameWith(ActiveCall hostCall) => name ?? (host ? hostCall.nameOrNumber : '$feed');
}
