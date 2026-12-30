import 'dart:async';

import 'package:flutter/foundation.dart';

import 'serial_queue.dart';

/// Runs the actions of one key one at a time, in the order they were handed over, while the
/// actions of different keys do not wait for each other.
///
/// For work that must keep its order per subject - the events of one call - where a subject
/// that is slow or stuck must not hold the others back. A key takes room only while it has
/// work: its queue goes when its last action completes, so a subject that never comes back
/// leaves nothing behind.
///
/// Two things are the caller's: an action that never completes holds its key for good, with
/// every later action of that key behind it, so an action that can hang brings its own
/// timeout; and an action must not hand over another action of its own key and wait for it -
/// the inner one waits for the outer to finish.
class KeyedSerialQueue<K> {
  final Map<K, _KeyQueue> _queues = {};

  /// Runs [action] after everything already queued for [key], and hands back what it returns -
  /// the error included, if it throws. A failed action does not stop the ones queued behind it.
  Future<T> run<T>(K key, Future<T> Function() action) {
    final keyQueue = _queues.putIfAbsent(key, _KeyQueue.new);
    keyQueue.pending++;
    final result = keyQueue.queue.run(action);
    void done() {
      if (--keyQueue.pending == 0) _queues.remove(key);
    }

    // On a copy of the result, as the queue itself does with its tail: the caller gets the
    // queue's own future, so a failure it does not listen to is no more an unhandled error
    // here than it is with a plain SerialQueue.
    unawaited(result.then((_) => done(), onError: (Object _, StackTrace _) => done()));
    return result;
  }

  /// How many keys have work queued or running.
  @visibleForTesting
  int get busyKeys => _queues.length;
}

class _KeyQueue {
  final SerialQueue queue = SerialQueue();

  /// Actions handed over and not completed yet, the running one included.
  int pending = 0;
}
