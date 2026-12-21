import 'package:clock/clock.dart';

/// A set whose members leave by themselves, each after a time of its own.
///
/// Kept in memory. A member whose time is over is dropped when it is next
/// asked about, so nothing runs in between.
///
/// Example: what is left alone for a while after a failure.
/// ```dart
/// final resting = ExpiringSet<String>();
///
/// resting.add('file-1', const Duration(seconds: 30));
/// resting.contains('file-1'); // true for the next 30 seconds
/// ```
class ExpiringSet<T> {
  final _until = <T, DateTime>{};

  /// Puts [member] in for [ttl] from now. One already in gets the new time.
  void add(T member, Duration ttl) => _until[member] = clock.now().add(ttl);

  /// Whether [member] is in, its time not over yet.
  bool contains(T member) {
    final until = _until[member];
    if (until == null) return false;
    if (clock.now().isBefore(until)) return true;
    _until.remove(member);
    return false;
  }

  /// Takes [member] out before its time.
  void remove(T member) => _until.remove(member);

  /// Empties the set.
  void clear() => _until.clear();
}
