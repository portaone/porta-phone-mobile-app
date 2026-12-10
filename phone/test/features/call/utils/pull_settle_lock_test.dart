import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/utils/utils.dart';

void main() {
  late List<String> released;
  late bool resumeDue;
  late PullSettleLock lock;

  void create() {
    released = [];
    resumeDue = false;
    lock = PullSettleLock(onReleased: released.add, resumeDue: (_) => resumeDue);
  }

  test('is released once the call stays quiet for the settling time', () {
    fakeAsync((async) {
      create();
      lock.start('a');
      expect(lock.isLocked('a'), isTrue);

      async.elapse(const Duration(milliseconds: 1499));
      expect(released, isEmpty);
      async.elapse(const Duration(milliseconds: 1));

      expect(released, ['a']);
      expect(lock.isLocked('a'), isFalse);
    });
  });

  test('every offer of the server starts the quiet time again', () {
    fakeAsync((async) {
      create();
      lock.start('a');
      for (var i = 0; i < 4; i++) {
        async.elapse(const Duration(milliseconds: 1000));
        lock.activity('a');
      }
      async.elapse(const Duration(milliseconds: 1499));
      expect(released, isEmpty);

      async.elapse(const Duration(milliseconds: 1));
      expect(released, ['a']);
    });
  });

  test('waits for the resume that is due, then for the answer to its offer', () {
    fakeAsync((async) {
      create();
      resumeDue = true;
      lock.start('a');
      async.elapse(const Duration(seconds: 3));
      expect(released, isEmpty, reason: 'the resume goes out at the same moment');

      resumeDue = false;
      lock.offerSent('a');
      async.elapse(const Duration(seconds: 3));
      expect(released, isEmpty, reason: 'its re-INVITE is still open');

      lock.offerDone('a');
      async.elapse(const Duration(milliseconds: 1500));
      expect(released, ['a']);
    });
  });

  test('is released at the cap whatever is still going on', () {
    fakeAsync((async) {
      create();
      lock.start('a');
      lock.offerSent('a');
      async.elapse(const Duration(milliseconds: 7999));
      expect(released, isEmpty);

      async.elapse(const Duration(milliseconds: 1));
      expect(released, ['a']);
    });
  });

  test('a later accept of the same call does not lock it again, a dropped call releases nothing', () {
    fakeAsync((async) {
      create();
      lock.start('a');
      async.elapse(const Duration(seconds: 1));
      lock.start('a');
      async.elapse(const Duration(milliseconds: 500));
      expect(released, ['a'], reason: 'the second accept did not start the quiet time again');

      lock.start('b');
      lock.drop('b');
      async.elapse(const Duration(seconds: 10));

      expect(released, ['a']);
      expect(lock.isLocked('b'), isFalse);
    });
  });
}
