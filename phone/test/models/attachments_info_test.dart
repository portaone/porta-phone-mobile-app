import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

void main() {
  group('the limits for a sender', () {
    const limits = AttachmentsInfo(
      kinds: ['image'],
      maxCount: 10,
      maxMessageSize: 950000,
      tollFreeMaxMessageSize: 498750,
    );

    test('a toll-free number has the size the core sets for it, any other the ordinary one', () {
      expect(limits.forSender('+18005550101').maxMessageSize, 498750);
      expect(limits.forSender('18005550101').maxMessageSize, 498750);
      expect(limits.forSender('+12025550101').maxMessageSize, 950000);
      // A sender not known, or no number at all, is not taken for a toll-free one.
      expect(limits.forSender(null).maxMessageSize, 950000);
      expect(limits.forSender('1124').maxMessageSize, 950000);
    });

    test('nothing else of the limits changes with the sender', () {
      final tollFree = limits.forSender('+18005550101');
      expect((tollFree.kinds, tollFree.maxCount), (limits.kinds, limits.maxCount));
    });

    test('where the core sets one size for every sender the limits are as they came', () {
      const one = AttachmentsInfo(maxMessageSize: 950000);
      expect(identical(one.forSender('+18005550101'), one), isTrue);
    });
  });
}
