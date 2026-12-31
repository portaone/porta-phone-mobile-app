import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/utils/utils.dart';

void main() {
  late bool answers;
  late int asked;
  late StreamController<void> hint;

  setUp(() {
    answers = true;
    asked = 0;
    hint = StreamController<void>.broadcast();
  });

  tearDown(() => hint.close());

  WhenReachable server({Duration recheckEvery = const Duration(minutes: 1)}) => WhenReachable(
    check: () async {
      asked++;
      return answers;
    },
    hints: [hint.stream],
    recheckEvery: recheckEvery,
  );

  bool lost(Object error) => error is SocketException;

  test('a request that ends well is answered as it is, and the server is not asked', () {
    fakeAsync((async) {
      final reach = server();
      int? got;
      unawaited(reach.run(() async => 7, isConnectionFailure: lost).then((value) => got = value));
      async.flushMicrotasks();

      expect((got, asked), (7, 0));
      expect(reach.reachable.value, isTrue);
      reach.dispose();
    });
  });

  test('a failure that is not of the connection goes to the caller, and the server is not asked', () {
    fakeAsync((async) {
      final reach = server();
      Object? failure;
      unawaited(
        reach
            .run<void>(() async => throw ArgumentError('refused'), isConnectionFailure: lost)
            .catchError((Object e) => failure = e),
      );
      async.flushMicrotasks();

      expect(failure, isArgumentError);
      expect(asked, 0);
      reach.dispose();
    });
  });

  test('a lost connection with the server answering is the request\'s own failure', () {
    fakeAsync((async) {
      final reach = server();
      Object? failure;
      var made = 0;
      unawaited(
        reach
            .run<void>(() async {
              made++;
              throw const SocketException('Connection reset by peer');
            }, isConnectionFailure: lost)
            .catchError((Object e) => failure = e),
      );
      async.flushMicrotasks();

      expect(failure, isA<SocketException>());
      expect((made, asked), (1, 1));
      expect(reach.reachable.value, isTrue);
      reach.dispose();
    });
  });

  test('with the server out of reach the request waits, and is made again once it answers', () {
    fakeAsync((async) {
      final reach = server();
      answers = false;
      var made = 0;
      var waiting = 0;
      String? got;
      Object? failure;
      final changes = <bool>[];
      reach.reachable.addListener(() => changes.add(reach.reachable.value));
      unawaited(
        reach
            .run(
              () async {
                made++;
                if (!answers) throw const SocketException('No route to host');
                return 'stored';
              },
              isConnectionFailure: lost,
              onWaiting: () => waiting++,
            )
            .then((value) => got = value, onError: (Object e) => failure = e),
      );
      async.flushMicrotasks();

      expect((made, waiting, asked), (1, 1, 1));
      expect(reach.reachable.value, isFalse);

      // Asked again every minute, for as long as it takes; nothing is made.
      async.elapse(const Duration(minutes: 30));
      expect(asked, 31);
      expect((made, got, failure), (1, null, null));

      answers = true;
      async.elapse(const Duration(minutes: 1));

      expect((made, got, failure), (2, 'stored', null));
      expect(changes, [false, true]);
      // In reach again, it is asked no more.
      final before = asked;
      async.elapse(const Duration(minutes: 10));
      expect(asked, before);
      reach.dispose();
    });
  });

  test('a hint has the server asked at once, not at its turn', () {
    fakeAsync((async) {
      final reach = server();
      answers = false;
      String? got;
      unawaited(
        reach
            .run(() async => answers ? 'stored' : throw const SocketException('No route'), isConnectionFailure: lost)
            .then((value) => got = value),
      );
      async.flushMicrotasks();
      expect(got, isNull);

      // The network changed, or a socket to the same server connected.
      answers = true;
      hint.add(null);
      async.flushMicrotasks();

      expect(got, 'stored');
      reach.dispose();
    });
  });

  test('a hint tells of a server gone before any request found it so', () {
    fakeAsync((async) {
      final reach = server();
      answers = false;

      hint.add(null);
      async.flushMicrotasks();

      expect(reach.reachable.value, isFalse);
      reach.dispose();
    });
  });

  test('all who wait are served by one question, and each is made again', () {
    fakeAsync((async) {
      final reach = server();
      answers = false;
      final got = <String>[];
      for (final name in ['a', 'b', 'c']) {
        unawaited(
          reach
              .run(() async => answers ? name : throw const SocketException('No route'), isConnectionFailure: lost)
              .then(got.add),
        );
      }
      async.flushMicrotasks();
      expect(asked, 1);

      answers = true;
      async.elapse(const Duration(minutes: 1));

      expect(got, unorderedEquals(['a', 'b', 'c']));
      expect(asked, 2);
      reach.dispose();
    });
  });

  test('a wait called off ends as stopped, and the others go on waiting', () {
    fakeAsync((async) {
      final reach = server();
      answers = false;
      final cancel = Completer<void>();
      Object? failure;
      String? got;
      unawaited(
        reach
            .run<void>(
              () async => throw const SocketException('No route'),
              isConnectionFailure: lost,
              cancel: cancel.future,
            )
            .catchError((Object e) => failure = e),
      );
      unawaited(
        reach
            .run(() async => answers ? 'kept' : throw const SocketException('No route'), isConnectionFailure: lost)
            .then((value) => got = value),
      );
      async.flushMicrotasks();

      cancel.complete();
      async.flushMicrotasks();
      expect(failure, isA<WhenReachableStopped>());
      expect(got, isNull);

      answers = true;
      async.elapse(const Duration(minutes: 1));
      expect(got, 'kept');
      reach.dispose();
    });
  });

  test('disposed, it stops who waits, asks no more and leaves no timer', () {
    fakeAsync((async) {
      final reach = server();
      answers = false;
      Object? failure;
      unawaited(
        reach
            .run<void>(() async => throw const SocketException('No route'), isConnectionFailure: lost)
            .catchError((Object e) => failure = e),
      );
      async.flushMicrotasks();

      reach.dispose();
      async.flushMicrotasks();
      final before = asked;
      hint.add(null);
      async.elapse(const Duration(minutes: 5));

      expect(failure, isA<WhenReachableStopped>());
      expect(asked, before);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('a check that fails by itself is a server not reached', () {
    fakeAsync((async) {
      final reach = WhenReachable(check: () async => throw StateError('the check broke'));
      var waiting = 0;
      unawaited(
        reach
            .run<void>(
              () async => throw const SocketException('No route'),
              isConnectionFailure: lost,
              onWaiting: () => waiting++,
            )
            .catchError((Object _) {}),
      );
      async.flushMicrotasks();

      expect(waiting, 1);
      expect(reach.reachable.value, isFalse);
      reach.dispose();
    });
  });
}
