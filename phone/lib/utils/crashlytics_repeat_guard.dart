/// Lets a report from one place through once in a while and counts the rest.
///
/// One defect can raise the same error many times a minute: a database
/// connection that stays closed fails every write, a timer retries a request
/// that keeps failing. Crashlytics keeps only the latest eight non-fatal
/// events that are not sent yet, so such a burst pushes out the rare events a
/// report is needed for, and adds nothing: the first event says what happened,
/// the count says how often.
///
/// The memory is this isolate's own and lasts as long as the isolate.
class CrashlyticsRepeatGuard {
  CrashlyticsRepeatGuard({this.window = const Duration(hours: 1), this.capacity = 200, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// How long after a report the same key is not let through again.
  final Duration window;

  /// How many keys are remembered. Past that the oldest are forgotten, so a
  /// forgotten key is let through early rather than the memory growing.
  final int capacity;

  final DateTime Function() _clock;

  final _entries = <String, _Entry>{};

  /// Whether a report under [key] goes through now.
  ///
  /// Returns null when it does not: the same key was let through less than
  /// [window] ago. Otherwise returns how many reports under the key were held
  /// back since the last one that went through, 0 for a first one.
  int? admit(String key) {
    final now = _clock();
    final entry = _entries[key];

    if (entry != null && now.difference(entry.admittedAt) < window) {
      entry.heldBack++;
      return null;
    }

    final heldBack = entry?.heldBack ?? 0;
    // Removed first, so that the key becomes the newest one.
    _entries.remove(key);
    _entries[key] = _Entry(now);
    while (_entries.length > capacity) {
      _entries.remove(_entries.keys.first);
    }

    return heldBack;
  }
}

class _Entry {
  _Entry(this.admittedAt);

  final DateTime admittedAt;
  int heldBack = 0;
}
