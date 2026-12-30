import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/utils/keyed_serial_queue.dart';

/// The queue exists for work that must keep its order per subject - the events of one call -
/// without one subject holding the others back, so what it owes is order inside a key,
/// independence between keys, and no trace of a key that has no work left.
void main() {
  test('the actions of one key run one at a time, in the order they were handed over', () async {
    final queue = KeyedSerialQueue<String>();
    final log = <String>[];
    final first = Completer<void>();

    final one = queue.run('a', () async {
      log.add('one starts');
      await first.future;
      log.add('one ends');
    });
    final two = queue.run('a', () async => log.add('two runs'));

    await pumpEventQueue();
    expect(log, ['one starts'], reason: 'the second waits for the first to finish');

    first.complete();
    await Future.wait([one, two]);
    expect(log, ['one starts', 'one ends', 'two runs']);
  });

  test('an action of another key does not wait for a key that is stuck', () async {
    final queue = KeyedSerialQueue<String>();
    final stuck = Completer<void>();
    final log = <String>[];

    final held = queue.run('a', () => stuck.future);
    final behind = queue.run('a', () async => log.add('a, behind the stuck one'));
    final other = queue.run('b', () async => log.add('b'));
    // Not awaited before the check: one queue for every key would also get to it in the end.
    await pumpEventQueue();

    expect(log, ['b']);

    stuck.complete();
    await Future.wait([held, behind, other]);
    expect(log, ['b', 'a, behind the stuck one']);
  });

  test('a failed action is thrown to its own caller only, and the next of its key still runs', () async {
    final queue = KeyedSerialQueue<String>();

    final failing = queue.run<void>('a', () async => throw StateError('no'));
    final failed = expectLater(failing, throwsStateError);
    final after = queue.run('a', () async {
      await null;
      return 'ran anyway';
    });

    expect(await after, 'ran anyway');
    await failed;
  });

  test('a failure nobody listens to is not an unhandled error, and frees its key', () async {
    final queue = KeyedSerialQueue<String>();

    unawaited(queue.run<void>('a', () async => throw StateError('no')));
    await pumpEventQueue();

    expect(queue.busyKeys, 0);
  });

  // The key must stay for as long as any action of it is queued or running, not only until
  // the first of them completes: an action handed over then would start beside a running one.
  test('a key is kept while an action handed over later is still running', () async {
    final queue = KeyedSerialQueue<String>();
    final log = <String>[];
    final second = Completer<void>();

    final one = queue.run('a', () async => log.add('one'));
    final two = queue.run('a', () async {
      log.add('two starts');
      await second.future;
      log.add('two ends');
    });
    await one;
    final three = queue.run('a', () async => log.add('three'));
    await pumpEventQueue();

    expect(log, ['one', 'two starts'], reason: 'the third waits for the second');

    second.complete();
    await Future.wait([two, three]);
    expect(log, ['one', 'two starts', 'two ends', 'three']);
  });

  test('a key takes room only while it has work', () async {
    final queue = KeyedSerialQueue<String>();
    final first = Completer<void>();

    final one = queue.run('a', () => first.future);
    final two = queue.run('a', () async {});
    final other = queue.run<void>('b', () async => throw StateError('no'));
    await expectLater(other, throwsStateError);

    expect(queue.busyKeys, 1, reason: 'b is done, also with a failure; a still has two actions');

    first.complete();
    await Future.wait([one, two]);
    expect(queue.busyKeys, 0);
  });

  test('a key that comes back after it was forgotten keeps its order again', () async {
    final queue = KeyedSerialQueue<String>();
    await queue.run('a', () async {});
    final log = <String>[];
    final first = Completer<void>();

    final one = queue.run('a', () async {
      await first.future;
      log.add('one');
    });
    final two = queue.run('a', () async => log.add('two'));
    first.complete();
    await Future.wait([one, two]);

    expect(log, ['one', 'two']);
  });
}
