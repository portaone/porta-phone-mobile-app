import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/models/conference_without_video.dart';

void main() {
  group('ConferenceWithoutVideo', () {
    test('a call joined is in it until it leaves the same room', () {
      final marks = const ConferenceWithoutVideo().joined('a', 7);

      expect(marks.contains('a'), isTrue);
      expect(marks.contains('b'), isFalse);
      expect(marks.left('a', 7).contains('a'), isFalse);
    });

    test('leaving another room keeps the call in the one it is in now', () {
      final marks = const ConferenceWithoutVideo().joined('a', 7).joined('a', 8);

      expect(marks.left('a', 7).contains('a'), isTrue);
    });

    test('retain drops the calls that ended', () {
      final marks = const ConferenceWithoutVideo().joined('a', 7).joined('b', 7);

      final kept = marks.retain(['b', 'c']);

      expect(kept.contains('a'), isFalse);
      expect(kept.contains('b'), isTrue);
      expect(identical(kept.retain(['b']), kept), isTrue);
    });

    test('equal by content', () {
      expect(const ConferenceWithoutVideo().joined('a', 7), equals(const ConferenceWithoutVideo({'a': 7})));
      expect(const ConferenceWithoutVideo({'a': 7}), isNot(equals(const ConferenceWithoutVideo({'a': 8}))));
    });
  });
}
