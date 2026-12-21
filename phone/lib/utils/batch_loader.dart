import 'dart:async';

/// Loads values by key, in batches, and keeps them while they are fresh.
///
/// Keys asked for within [window] of each other go to the loader as one
/// call, of [maxBatch] keys at most: a screen that asks for many values in
/// the same moment costs one request, not one per value. A value is kept in
/// memory and handed out again while [isFresh] says so; a key the loader
/// leaves out of its answer has no value.
class BatchLoader<K, V> {
  BatchLoader(this._load, {required this.maxBatch, this.window = defaultWindow, bool Function(V value)? isFresh})
    : _isFresh = isFresh ?? _always;

  /// How long keys are collected for one call, unless told otherwise.
  static const defaultWindow = Duration(milliseconds: 20);

  static bool _always(Object? value) => true;

  /// The most keys one call of the loader takes.
  final int maxBatch;

  /// How long keys are collected for one call.
  final Duration window;

  final Future<Map<K, V>> Function(List<K> keys) _load;
  final bool Function(V value) _isFresh;

  final _known = <K, V>{};
  final _wanted = <K>{};
  Future<void>? _batch;

  /// The value of [key], or null when the loader gives none. [fresh] asks the
  /// loader again whatever is kept.
  Future<V?> of(K key, {bool fresh = false}) async {
    if (fresh) _known.remove(key);
    final known = _known[key];
    if (known != null && _isFresh(known)) return known;

    _wanted.add(key);
    await (_batch ??= _loadSoon());
    return _known[key];
  }

  Future<void> _loadSoon() async {
    await Future<void>.delayed(window);
    final keys = _wanted.toList();
    _wanted.clear();
    _batch = null;

    for (var start = 0; start < keys.length; start += maxBatch) {
      final end = start + maxBatch > keys.length ? keys.length : start + maxBatch;
      _known.addAll(await _load(keys.sublist(start, end)));
    }
  }
}
