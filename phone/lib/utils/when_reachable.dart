import 'dart:async';

import 'package:flutter/foundation.dart';

/// The wait of a request for its server ended with no server: who asked for
/// the request called it off, or the [WhenReachable] it waited in was disposed.
class WhenReachableStopped implements Exception {
  const WhenReachableStopped();

  @override
  String toString() => 'WhenReachableStopped()';
}

/// Runs requests to a server that may be out of reach, and keeps them waiting
/// while it is.
///
/// A request that fails because its connection went says nothing of what it
/// asked for when the server cannot be reached at all: no network, a network
/// with no way out, a server that restarts. Whoever counts such a failure
/// gives the request up for a reason that has nothing to do with it, and
/// whoever sends it again at once sends it into nothing. So [run] asks, after
/// such a failure, whether the server answers ([check]):
///
/// - it answers: the failure is the request's own and goes to the caller;
/// - it does not: the request waits here, and is made again once the server
///   is back. The caller sees none of that but the time it took.
///
/// One instance is shared by everything that talks to the same server, so the
/// server is asked once for all of them. It is asked again only while it is
/// out of reach: when one of the [hints] says something has changed - the
/// network, a socket to the same server that connected - and every
/// [recheckEvery] besides, for a change no hint tells of.
///
/// [reachable] is what the last answer was, for who has to decide without
/// waiting whether to begin at all.
class WhenReachable {
  WhenReachable({
    required Future<bool> Function() check,
    Iterable<Stream<Object?>> hints = const [],
    this.recheckEvery = defaultRecheckEvery,
  }) : _check = check {
    for (final hint in hints) {
      _hints.add(hint.listen((_) => unawaited(ask())));
    }
  }

  static const defaultRecheckEvery = Duration(minutes: 1);

  /// How often the server is asked again while it is out of reach and no hint
  /// comes.
  final Duration recheckEvery;

  final Future<bool> Function() _check;
  final _hints = <StreamSubscription<Object?>>[];
  final _reachable = ValueNotifier<bool>(true);
  final _waiting = <Completer<bool>>{};
  Timer? _recheck;
  Future<bool>? _asking;
  var _disposed = false;

  /// Whether the server answered when it was last asked; true until it was.
  ValueListenable<bool> get reachable => _reachable;

  /// Makes [request] and answers what it answers. A failure of it that
  /// [isConnectionFailure] takes for a lost connection is given to the caller
  /// only where the server answers; where it does not, [onWaiting] is told and
  /// the request is made again once the server is back, as often as it takes.
  ///
  /// [cancel] calls the wait off: [WhenReachableStopped] is thrown then, as it
  /// is when this is disposed with the request waiting. A request that is
  /// running is not touched by either.
  Future<T> run<T>(
    Future<T> Function() request, {
    required bool Function(Object error) isConnectionFailure,
    void Function()? onWaiting,
    Future<void>? cancel,
  }) async {
    while (true) {
      try {
        return await request();
      } catch (e) {
        if (_disposed || !isConnectionFailure(e)) rethrow;
        if (await ask()) rethrow;
        onWaiting?.call();
        if (!await _back(cancel)) throw const WhenReachableStopped();
      }
    }
  }

  /// Asks the server now, once for all who ask at the same time, and keeps
  /// the answer in [reachable]. A check that fails by itself is a server not
  /// reached.
  Future<bool> ask() async {
    if (_disposed) return _reachable.value;
    final answer = await (_asking ??= _answer().whenComplete(() => _asking = null));
    if (_disposed) return answer;

    if (answer) {
      _recheck?.cancel();
      _recheck = null;
    } else {
      _recheck ??= Timer.periodic(recheckEvery, (_) => unawaited(ask()));
    }
    _reachable.value = answer;
    if (answer) _release(true);
    return answer;
  }

  Future<bool> _answer() async {
    try {
      return await _check();
    } catch (_) {
      return false;
    }
  }

  /// Completes with true when the server is back, with false when [cancel]
  /// completes first or this is disposed.
  Future<bool> _back(Future<void>? cancel) {
    if (_disposed) return Future.value(false);
    if (_reachable.value) return Future.value(true);

    final waiter = Completer<bool>();
    _waiting.add(waiter);
    unawaited(
      cancel?.then((_) {
        if (_waiting.remove(waiter)) waiter.complete(false);
      }),
    );
    return waiter.future;
  }

  void _release(bool back) {
    final waiting = _waiting.toList();
    _waiting.clear();
    for (final waiter in waiting) {
      waiter.complete(back);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final hint in _hints) {
      unawaited(hint.cancel());
    }
    _hints.clear();
    _recheck?.cancel();
    _recheck = null;
    _release(false);
    _reachable.dispose();
  }
}
