import '../models/room_on_screen.dart';

/// Which of the room's pages a phone's call screen shows over its default
/// screen - the tiles, and one participant over them.
///
/// The tiles open by themselves once a room, on its first picture while the
/// screen is up; after that they are the user's to open. A screen that comes
/// up over a room that already has a picture - the call brought back from
/// minimized - starts on the default screen. A ringing call or the focus
/// moving out of the room brings back the default screen, and the room stays
/// there after them. The next room opens by itself again.
///
/// It knows nothing of widgets: the screen hands it the room on every change
/// of the calls and declares its routes from [open] and [participant].
class RoomPages {
  RoomPages(RoomOnScreen room) : _settled = room.hasPicture ? room.key : null;

  bool _open = false;
  String? _participant;

  /// The room whose tiles have opened by themselves already, or had a picture
  /// when the screen came up: they do not open by themselves again for it.
  /// `null` while there is none.
  Object? _settled;

  /// Whether the tiles are open.
  bool get open => _open;

  /// The participant whose page is over the tiles, by call id; `null` while
  /// the tiles are on top or closed.
  String? get participant => _open ? _participant : null;

  /// Follows a change of the calls. True when the tiles opened by themselves
  /// in it.
  bool follow(RoomOnScreen room) {
    // Calling somebody in through Add moves the focus out of the room: the
    // default screen shows that call, as it shows a ringing one and the end
    // of the room. The focus moving from one leg to another keeps the room
    // open; a participant who leaves takes his page with him.
    if (!room.applies) {
      _open = false;
      _participant = null;
    } else if (_participant != null && !room.lists(_participant!)) {
      _participant = null;
    }
    // A room that has ended: the next one opens by itself again.
    if (_settled != room.key) _settled = null;
    if (_open || !room.offersFullScreen || _settled != null) return false;
    _open = true;
    _settled = room.key;
    return true;
  }

  /// The user opens the tiles.
  void openByHand(RoomOnScreen room) {
    if (room.applies) _open = true;
  }

  /// The user leaves the tiles - their back arrow, the system Back or the
  /// keypad of More.
  void close() {
    _open = false;
    _participant = null;
  }

  void openParticipant(String callId) => _participant = callId;

  void closeParticipant() => _participant = null;
}
