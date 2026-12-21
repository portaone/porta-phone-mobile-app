import 'dart:async';

import 'package:logging/logging.dart';

final _logger = Logger('AttachmentsFetchQueue');

/// What a fetch ahead is for, in the order the queue serves them.
enum AttachmentFetchClass {
  /// What makes a conversation look whole: the core's thumbnails, the head
  /// of a video with none (from which its frame is cut), a contact's file. A
  /// few kilobytes each, a megabyte at most.
  look,

  /// A whole file, within the limit the user set for the network.
  whole,
}

/// The order of what the device fetches ahead, before anyone looks at it.
///
/// What the user looks at - a player's reads, a file opened, a thumbnail on
/// screen - never comes here: it is asked of the repository at once, and the
/// queue only keeps its own fetches few, so that it gives way.
///
/// Of what waits here:
/// - [AttachmentFetchClass.look] goes first, [lookSlots] at a time;
/// - [AttachmentFetchClass.whole] starts only while nothing of the first
///   class waits or runs, as many at a time as [wholeSlots] says, and none
///   while [holdWhole] says so (something plays on a network paid for);
/// - in each class, the newest message first. A burst of events - a sync
///   storing a page of history - is let settle for [settle] before the first
///   start, so that it is sorted rather than served in the order it came.
///
/// One entry per id and class: a second ask while it waits keeps the newer
/// time, while it runs is let be - the repository shares a fetch that runs.
/// [drop] takes out what waits of messages that are gone. A job's failure is
/// quiet: what is not fetched now is fetched when it is shown or opened.
///
/// While the device has no network ([offline]) nothing starts: a backlog
/// would otherwise start and fail job after job in seconds. A job that fails
/// for the network ([isNetworkFailure]) is put back to wait, up to
/// [maxAttempts] tries in all. A job that holds its slot longer than
/// [slotTimeout] - a fetch that stalled with no error - gives the slot back;
/// the fetch itself goes on, shared by the repository with whoever asks.
class AttachmentsFetchQueue {
  AttachmentsFetchQueue({
    required bool Function() holdWhole,
    required int Function() wholeSlots,
    bool Function() offline = _never,
    bool Function(Object error) isNetworkFailure = _none,
    this.lookSlots = defaultLookSlots,
    this.settle = defaultSettle,
    this.slotTimeout = defaultSlotTimeout,
  }) : _holdWhole = holdWhole,
       _wholeSlots = wholeSlots,
       _offline = offline,
       _isNetworkFailure = isNetworkFailure;

  static bool _never() => false;

  static bool _none(Object error) => false;

  /// How many fetches that make a conversation look whole run at a time: a
  /// thumbnail is a few kilobytes and a head a megabyte at most, so a few
  /// together fill a conversation quickly without taking the whole link.
  static const defaultLookSlots = 3;

  /// How long a burst of asks is let settle before the first start.
  static const defaultSettle = Duration(milliseconds: 300);

  /// How long a job may hold its slot. A download that gets no bytes fails
  /// on its own long before; this is for what the app cannot see stall - a
  /// call into the platform's player - and is long enough for a whole file
  /// within the limits on a slow network.
  static const defaultSlotTimeout = Duration(minutes: 10);

  /// How many times in all a job that fails for the network is tried.
  static const maxAttempts = 3;

  final int lookSlots;
  final Duration settle;
  final Duration slotTimeout;
  final bool Function() _holdWhole;
  final int Function() _wholeSlots;
  final bool Function() _offline;
  final bool Function(Object error) _isNetworkFailure;

  final _waiting = <String, _Entry>{};
  final _running = <String, _Entry>{};
  var _order = 0;
  Timer? _settling;
  final _deadlines = <Timer>{};
  var _disposed = false;

  /// The ids waiting in [kind], in the order they would start.
  List<String> waiting(AttachmentFetchClass kind) =>
      (_waiting.values.where((entry) => entry.kind == kind).toList()..sort(_newestFirst)).map((e) => e.id).toList();

  /// The ids running in [kind].
  Iterable<String> running(AttachmentFetchClass kind) =>
      _running.values.where((entry) => entry.kind == kind).map((entry) => entry.id);

  /// Asks for [fetch] of the attachment [id] of a message sent at [sentAt].
  /// Completes when the fetch is done, failed or dropped - for whoever waits
  /// to show what it brings, never with an error.
  Future<void> add(String id, AttachmentFetchClass kind, DateTime sentAt, Future<Object?> Function() fetch) {
    if (_disposed) return Future.value();
    final key = _keyOf(id, kind);
    final running = _running[key];
    if (running != null) return running.done.future;
    final known = _waiting[key];
    if (known != null) {
      if (sentAt.isAfter(known.sentAt)) _waiting[key] = known.copyWith(sentAt: sentAt, fetch: fetch);
      return known.done.future;
    }
    final entry = _Entry(id: id, kind: kind, sentAt: sentAt, order: _order++, fetch: fetch, done: Completer<void>());
    _waiting[key] = entry;
    _schedule();
    return entry.done.future;
  }

  /// Takes out what waits of the attachments [ids]; what runs ends as it will,
  /// and is not put back when it fails.
  void drop(Iterable<String> ids) {
    final gone = ids.toSet();
    _waiting.removeWhere((_, entry) {
      if (!gone.contains(entry.id)) return false;
      entry.finish();
      return true;
    });
    for (final entry in _running.values) {
      if (gone.contains(entry.id)) entry.dropped = true;
    }
  }

  /// Looks again at what may start: something that held them has changed -
  /// a player closed, the network came back or became Wi-Fi.
  void resume() => _pump();

  void dispose() {
    _disposed = true;
    _settling?.cancel();
    for (final deadline in _deadlines) {
      deadline.cancel();
    }
    _deadlines.clear();
    for (final entry in _waiting.values) {
      entry.finish();
    }
    _waiting.clear();
  }

  void _schedule() {
    if (_settling != null) return;
    if (settle == Duration.zero) {
      _pump();
      return;
    }
    _settling = Timer(settle, () {
      _settling = null;
      _pump();
    });
  }

  void _pump() {
    if (_disposed) return;
    while (true) {
      final next = _next();
      if (next == null) return;
      _start(next);
    }
  }

  _Entry? _next() {
    if (_offline()) return null;
    final looks = _waiting.values.where((entry) => entry.kind == AttachmentFetchClass.look).toList();
    final runningLooks = _running.values.where((entry) => entry.kind == AttachmentFetchClass.look).length;
    if (looks.isNotEmpty) {
      if (runningLooks >= lookSlots) return null;
      return (looks..sort(_newestFirst)).first;
    }
    // Whole files give way to everything that makes a conversation look whole.
    if (runningLooks > 0 || _holdWhole()) return null;
    final wholes = _waiting.values.where((entry) => entry.kind == AttachmentFetchClass.whole).toList();
    if (wholes.isEmpty) return null;
    final runningWholes = _running.length - runningLooks;
    if (runningWholes >= _wholeSlots()) return null;
    return (wholes..sort(_newestFirst)).first;
  }

  void _start(_Entry entry) {
    final key = _keyOf(entry.id, entry.kind);
    _waiting.remove(key);
    _running[key] = entry;
    // Counts only: an id is the key of the player's cache and is kept out of logs.
    _logger.fine(
      'A fetch ahead started (${entry.kind.name}): ${running(entry.kind).length} of its class running, '
      '${_waiting.length} waiting',
    );
    Future<Object?> fetch;
    try {
      fetch = entry.fetch();
    } catch (e) {
      fetch = Future.error(e);
    }
    // The slot is given back once: when the job ends, or when it has held
    // the slot too long, whichever comes first.
    var held = true;
    bool release() {
      if (!held) return false;
      held = false;
      if (identical(_running[key], entry)) _running.remove(key);
      return true;
    }

    late final Timer deadline;
    deadline = Timer(slotTimeout, () {
      _deadlines.remove(deadline);
      if (!release()) return;
      _logger.fine('A fetch ahead held its slot too long (${entry.kind.name}); it goes on without it');
      entry.finish();
      _pump();
    });
    _deadlines.add(deadline);
    unawaited(
      fetch.then<void>(
        (_) {
          deadline.cancel();
          _deadlines.remove(deadline);
          if (release()) entry.finish();
          _pump();
        },
        onError: (Object e) {
          deadline.cancel();
          _deadlines.remove(deadline);
          if (!release()) return;
          final again = !_disposed && !entry.dropped && entry.attempts < maxAttempts && _isNetworkFailure(e);
          _logger.fine('A file was not fetched ahead: ${e.runtimeType}${again ? ', tried again later' : ''}');
          if (again && !_waiting.containsKey(key)) {
            _waiting[key] = entry.again();
          } else {
            entry.finish();
          }
          _pump();
        },
      ),
    );
  }

  static int _newestFirst(_Entry a, _Entry b) {
    final byTime = b.sentAt.compareTo(a.sentAt);
    return byTime != 0 ? byTime : a.order.compareTo(b.order);
  }

  static String _keyOf(String id, AttachmentFetchClass kind) => '${kind.index}:$id';
}

class _Entry {
  _Entry({
    required this.id,
    required this.kind,
    required this.sentAt,
    required this.order,
    required this.fetch,
    required this.done,
    this.attempts = 1,
  });

  final String id;
  final AttachmentFetchClass kind;
  final DateTime sentAt;
  final int order;
  final Future<Object?> Function() fetch;
  final Completer<void> done;

  /// Which try of the job this is, counting from 1.
  final int attempts;

  /// Its message went while it ran: it is not put back.
  bool dropped = false;

  void finish() {
    if (!done.isCompleted) done.complete();
  }

  _Entry copyWith({required DateTime sentAt, required Future<Object?> Function() fetch}) =>
      _Entry(id: id, kind: kind, sentAt: sentAt, order: order, fetch: fetch, done: done, attempts: attempts);

  /// The same job, to be tried once more.
  _Entry again() =>
      _Entry(id: id, kind: kind, sentAt: sentAt, order: order, fetch: fetch, done: done, attempts: attempts + 1);
}
