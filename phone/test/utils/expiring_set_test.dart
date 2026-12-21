import 'package:flutter_test/flutter_test.dart';

import 'package:clock/clock.dart';

import 'package:webtrit_phone/utils/utils.dart';

void main() {
  test('a member is in until its time is over, and no other is', () {
    var now = DateTime(2026, 12, 29, 10);
    withClock(Clock(() => now), () {
      final set = ExpiringSet<String>()..add('a', const Duration(seconds: 30));

      expect(set.contains('a'), isTrue);
      expect(set.contains('b'), isFalse);

      now = now.add(const Duration(seconds: 29));
      expect(set.contains('a'), isTrue);

      now = now.add(const Duration(seconds: 1));
      expect(set.contains('a'), isFalse);
    });
  });

  test('each member has a time of its own', () {
    var now = DateTime(2026, 12, 29, 10);
    withClock(Clock(() => now), () {
      final set = ExpiringSet<String>()
        ..add('short', const Duration(seconds: 2))
        ..add('long', const Duration(minutes: 5));

      now = now.add(const Duration(seconds: 10));
      expect(set.contains('short'), isFalse);
      expect(set.contains('long'), isTrue);
    });
  });

  test('a member added again gets the new time', () {
    var now = DateTime(2026, 12, 29, 10);
    withClock(Clock(() => now), () {
      final set = ExpiringSet<String>()
        ..add('a', const Duration(seconds: 2))
        ..add('a', const Duration(seconds: 8));

      now = now.add(const Duration(seconds: 5));
      expect(set.contains('a'), isTrue);
    });
  });

  test('a member taken out, and a set emptied, hold nothing', () {
    final set = ExpiringSet<String>()
      ..add('a', const Duration(minutes: 1))
      ..add('b', const Duration(minutes: 1))
      ..remove('a');

    expect(set.contains('a'), isFalse);
    expect(set.contains('b'), isTrue);

    set.clear();
    expect(set.contains('b'), isFalse);
  });
}
