import 'package:flutter/foundation.dart';

/// The calls whose far end put them into a conference that has no video room,
/// by call id, with the room: video sent on such a call reaches nobody, so the
/// call offers no camera and no screen sharing.
///
/// Told by `conference_joined` (video false) and ended by `conference_left`
/// with the same room. After a reconnect the handshake gives the whole set
/// again ([ConferenceWithoutVideo.new] from its lines): nothing of the events
/// is kept across it, so a `conference_left` that came while the app had no
/// socket leaves no call marked.
@immutable
class ConferenceWithoutVideo {
  const ConferenceWithoutVideo([this._rooms = const {}]);

  /// Call id -> the room the call is in.
  final Map<String, int> _rooms;

  /// Whether the call [callId] is in a conference without video.
  bool contains(String callId) => _rooms.containsKey(callId);

  /// [callId] joined [room].
  ConferenceWithoutVideo joined(String callId, int room) => ConferenceWithoutVideo({..._rooms, callId: room});

  /// [callId] left [room]; a call that is in another room by now stays.
  ConferenceWithoutVideo left(String callId, int room) {
    if (_rooms[callId] != room) return this;
    return ConferenceWithoutVideo({..._rooms}..remove(callId));
  }

  /// Only the calls among [callIds]: the others have ended.
  ConferenceWithoutVideo retain(Iterable<String> callIds) {
    final ids = callIds.toSet();
    if (_rooms.keys.every(ids.contains)) return this;
    return ConferenceWithoutVideo({
      for (final MapEntry(:key, :value) in _rooms.entries)
        if (ids.contains(key)) key: value,
    });
  }

  @override
  bool operator ==(Object other) => other is ConferenceWithoutVideo && mapEquals(other._rooms, _rooms);

  @override
  int get hashCode => Object.hashAllUnordered(_rooms.entries.map((e) => Object.hash(e.key, e.value)));

  @override
  String toString() => 'ConferenceWithoutVideo($_rooms)';
}
