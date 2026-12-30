import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/services/attachments_preload_worker.dart';

void main() {
  const look = AttachmentFetchClass.look;
  const whole = AttachmentFetchClass.whole;
  final t0 = DateTime(2026, 12, 19, 12);
  DateTime at(int minutes) => t0.add(Duration(minutes: minutes));

  late List<String> started;
  late Map<String, Completer<void>> jobs;
  late bool hold;
  late int wholeSlots;

  setUp(() {
    started = [];
    jobs = {};
    hold = false;
    wholeSlots = 1;
  });

  AttachmentsFetchQueue queue({Duration settle = Duration.zero}) =>
      AttachmentsFetchQueue(holdWhole: () => hold, wholeSlots: () => wholeSlots, settle: settle);

  Future<Object?> Function() job(String name) => () {
    started.add(name);
    return (jobs[name] = Completer<void>()).future;
  };

  void finish(String name) => jobs[name]!.complete();

  test('a burst of asks is served newest first, no more at a time than the slots', () {
    fakeAsync((async) {
      final q = queue(settle: const Duration(milliseconds: 300));
      for (var i = 0; i < 6; i++) {
        q.add('m$i', look, at(i), job('m$i'));
      }
      expect(started, isEmpty);

      async.elapse(const Duration(milliseconds: 300));
      expect(started, ['m5', 'm4', 'm3']);

      // A newer one while the slots are full goes before the older that wait.
      q.add('m9', look, at(9), job('m9'));
      finish('m4');
      async.flushMicrotasks();
      expect(started, ['m5', 'm4', 'm3', 'm9']);
      finish('m5');
      finish('m3');
      async.flushMicrotasks();
      expect(started, ['m5', 'm4', 'm3', 'm9', 'm2', 'm1']);
      q.dispose();
    });
  });

  test('whole files wait until nothing that makes a conversation look whole waits or runs', () {
    fakeAsync((async) {
      final q = queue();
      q.add('v1', whole, at(5), job('w:v1'));
      expect(started, ['w:v1']);

      q.add('v2', whole, at(6), job('w:v2'));
      q.add('p1', look, at(1), job('l:p1'));
      // The look starts at once; the second whole file waits for its slot and for the look.
      expect(started, ['w:v1', 'l:p1']);
      finish('w:v1');
      async.flushMicrotasks();
      expect(started, ['w:v1', 'l:p1']);

      finish('l:p1');
      async.flushMicrotasks();
      expect(started, ['w:v1', 'l:p1', 'w:v2']);
      q.dispose();
    });
  });

  test('as many whole files at a time as the slots say, read anew each time', () {
    fakeAsync((async) {
      final q = queue(settle: const Duration(milliseconds: 300));
      wholeSlots = 2;
      for (var i = 0; i < 4; i++) {
        q.add('f$i', whole, at(i), job('f$i'));
      }
      async.elapse(const Duration(milliseconds: 300));
      expect(started, ['f3', 'f2']);

      wholeSlots = 1;
      finish('f3');
      async.flushMicrotasks();
      expect(started, ['f3', 'f2']);
      finish('f2');
      async.flushMicrotasks();
      expect(started, ['f3', 'f2', 'f1']);
      q.dispose();
    });
  });

  test('whole files are held while told so, and go on when resumed', () {
    fakeAsync((async) {
      final q = queue();
      hold = true;
      q.add('f1', whole, at(1), job('f1'));
      q.add('p1', look, at(0), job('p1'));
      // What makes a conversation look whole is never held.
      expect(started, ['p1']);
      finish('p1');
      async.flushMicrotasks();
      expect(started, ['p1']);

      hold = false;
      q.resume();
      expect(started, ['p1', 'f1']);
      q.dispose();
    });
  });

  test(
    'one entry per id and class: asked again while it waits it keeps the newer time, while it runs it is let be',
    () {
      fakeAsync((async) {
        final q = queue(settle: const Duration(milliseconds: 300));
        q.add('a', look, at(1), job('a'));
        q.add('b', look, at(2), job('b'));
        q.add('a', look, at(3), job('a'));
        expect(q.waiting(look), ['a', 'b']);
        // The same id in the other class is another entry.
        q.add('a', whole, at(1), job('wa'));
        expect(q.waiting(whole), ['a']);

        async.elapse(const Duration(milliseconds: 300));
        expect(started, ['a', 'b']);
        q.add('a', look, at(4), job('a'));
        expect(started, ['a', 'b']);
        expect(q.running(look), unorderedEquals(['a', 'b']));
        q.dispose();
      });
    },
  );

  test('what waits of attachments that are gone is dropped', () {
    fakeAsync((async) {
      final q = queue(settle: const Duration(milliseconds: 300));
      q.add('a', look, at(1), job('a'));
      q.add('b', look, at(2), job('b'));
      q.add('b', whole, at(2), job('wb'));
      q.drop(['b']);

      async.elapse(const Duration(milliseconds: 300));
      expect(started, ['a']);
      expect(q.waiting(whole), isEmpty);
      q.dispose();
    });
  });

  test('a failure is quiet and frees its slot', () {
    fakeAsync((async) {
      final q = AttachmentsFetchQueue(holdWhole: () => false, wholeSlots: () => 1, lookSlots: 1, settle: Duration.zero);
      q.add('a', look, at(2), () {
        started.add('a');
        return Future<void>.error(StateError('network'));
      });
      q.add('b', look, at(1), () {
        started.add('b');
        throw StateError('at once');
      });
      q.add('c', look, at(0), job('c'));
      async.flushMicrotasks();
      expect(started, ['a', 'b', 'c']);
      q.dispose();
    });
  });

  group('without a network', () {
    late bool offline;

    setUp(() => offline = false);

    AttachmentsFetchQueue held({Duration slotTimeout = AttachmentsFetchQueue.defaultSlotTimeout}) =>
        AttachmentsFetchQueue(
          holdWhole: () => hold,
          wholeSlots: () => wholeSlots,
          offline: () => offline,
          isNetworkFailure: (e) => e is StateError,
          settle: Duration.zero,
          slotTimeout: slotTimeout,
        );

    test('nothing starts while the device has no network, and all goes on when it is back', () {
      fakeAsync((async) {
        final q = held();
        offline = true;
        q.add('p1', look, at(1), job('p1'));
        q.add('f1', whole, at(2), job('f1'));
        async.elapse(const Duration(seconds: 1));
        expect(started, isEmpty);

        offline = false;
        q.resume();
        expect(started, ['p1']);
        q.dispose();
      });
    });

    test('a job that fails for the network is put back, a bounded number of times', () {
      fakeAsync((async) {
        final q = held();
        var tries = 0;
        var done = false;
        unawaited(
          q
              .add('p1', look, at(1), () {
                tries++;
                offline = true;
                return Future<void>.error(StateError('no route to host'));
              })
              .then((_) => done = true),
        );
        async.flushMicrotasks();
        expect(tries, 1);
        // Back in the queue, held while the device has no network.
        expect(q.waiting(look), ['p1']);
        expect(done, isFalse);

        for (var i = 2; i <= AttachmentsFetchQueue.maxAttempts; i++) {
          offline = false;
          q.resume();
          async.flushMicrotasks();
          expect(tries, i);
        }
        // The last try is not put back: it ends as a quiet failure.
        expect(q.waiting(look), isEmpty);
        expect(done, isTrue);
        q.dispose();
      });
    });

    test('a job that fails for another reason is not put back', () {
      fakeAsync((async) {
        final q = held();
        q.add('p1', look, at(1), () => Future<void>.error(ArgumentError('broken')));
        async.flushMicrotasks();
        expect(q.waiting(look), isEmpty);
        q.dispose();
      });
    });

    test('a job dropped while it runs is not put back when it fails for the network', () {
      fakeAsync((async) {
        final q = held();
        final running = Completer<void>();
        q.add('p1', look, at(1), () => running.future);
        async.flushMicrotasks();
        q.drop(['p1']);
        running.completeError(StateError('network'));
        async.flushMicrotasks();
        expect(q.waiting(look), isEmpty);
        q.dispose();
      });
    });

    test('a job that never ends gives its slot back after a while', () {
      fakeAsync((async) {
        final q = AttachmentsFetchQueue(
          holdWhole: () => false,
          wholeSlots: () => 1,
          lookSlots: 1,
          settle: Duration.zero,
          slotTimeout: const Duration(minutes: 1),
        );
        q.add('stuck', look, at(2), job('stuck'));
        q.add('next', look, at(1), job('next'));
        async.elapse(const Duration(seconds: 59));
        expect(started, ['stuck']);

        async.elapse(const Duration(seconds: 1));
        expect(started, ['stuck', 'next']);
        expect(q.running(look), ['next']);
        // Its late end frees nothing it no longer holds.
        finish('stuck');
        async.flushMicrotasks();
        expect(q.running(look), ['next']);
        q.dispose();
      });
    });
  });

  test('disposed while jobs run, it starts nothing when they end', () {
    fakeAsync((async) {
      final q = queue();
      q.add('a', look, at(2), job('a'));
      q.add('b', whole, at(1), job('b'));
      async.flushMicrotasks();
      expect(started, ['a']);

      q.dispose();
      finish('a');
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 1));
      expect(started, ['a']);
    });
  });

  test('once disposed it starts nothing', () {
    fakeAsync((async) {
      final q = queue(settle: const Duration(milliseconds: 300));
      q.add('a', look, at(1), job('a'));
      q.dispose();
      async.elapse(const Duration(seconds: 1));
      q.add('b', look, at(2), job('b'));
      async.elapse(const Duration(seconds: 1));
      expect(started, isEmpty);
    });
  });
}
