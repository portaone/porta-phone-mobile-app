import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';

import 'package:signaling/src/exceptions.dart';
import 'package:signaling/src/transaction.dart';

void main() {
  const clientId = 0;
  const timeout = Duration(seconds: 5);

  // Helper to suppress unhandled future errors inside fakeAsync blocks.
  // catchError must return the same type as the future.
  void suppressError(Transaction tx) {
    unawaited(tx.future.catchError((_) => <String, dynamic>{}));
  }

  group('Transaction.handleResponse', () {
    test('cancels timeout — timer does not fire after response', () {
      fakeAsync((async) {
        final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);
        tx.handleResponse({'response': 'ack'});

        Object? error;
        unawaited(
          tx.future.catchError((e) {
            error = e;
            return <String, dynamic>{};
          }),
        );
        async.elapse(timeout * 2);

        expect(error, isNull);
      });
    });

    test('second call is silently ignored — no StateError', () async {
      final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);
      tx.handleResponse({'first': true});
      expect(() => tx.handleResponse({'second': true}), returnsNormally);
      expect(await tx.future, {'first': true});
    });

    test('late call after timeout does not throw StateError', () {
      fakeAsync((async) {
        final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);
        suppressError(tx);
        async.elapse(timeout);
        expect(() => tx.handleResponse({'late': 'response'}), returnsNormally);
      });
    });
  });

  group('Transaction.timeOutNow', () {
    test('ends the wait with the timeout exception before the timeout', () {
      final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);
      tx.timeOutNow();

      expect(tx.future, throwsA(isA<SignalingTransactionTimeoutException>()));
    });

    test('does nothing to a transaction already answered', () async {
      final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);
      tx.handleResponse({'response': 'ack'});
      tx.timeOutNow();

      expect(await tx.future, {'response': 'ack'});
    });
  });

  group('Transaction.terminateByDisconnect', () {
    test('cancels timeout — timer does not fire after disconnect', () {
      fakeAsync((async) {
        final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);

        Object? capturedError;
        unawaited(
          tx.future.catchError((e) {
            capturedError = e;
            return <String, dynamic>{};
          }),
        );

        tx.terminateByDisconnect();
        async.flushMicrotasks();
        async.elapse(timeout * 2);

        expect(capturedError, isA<SignalingTransactionTerminateByDisconnectException>());
      });
    });

    test('late call after timeout does not throw StateError', () {
      fakeAsync((async) {
        final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);
        suppressError(tx);
        async.elapse(timeout);
        expect(() => tx.terminateByDisconnect(1001, 'going away'), returnsNormally);
      });
    });
  });

  group('Transaction timeout', () {
    test('completes future with timeout error after duration elapses', () {
      fakeAsync((async) {
        final tx = Transaction(signalingClientId: clientId, timeoutDuration: timeout);

        Object? capturedError;
        unawaited(
          tx.future.catchError((e) {
            capturedError = e;
            return <String, dynamic>{};
          }),
        );

        expect(capturedError, isNull);
        async.elapse(timeout);
        expect(capturedError, isA<SignalingTransactionTimeoutException>());
      });
    });
  });
}
