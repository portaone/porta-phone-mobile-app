import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_shares.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  group('the part of a message a file may take', () {
    const photo = (floor: 40000, weight: 1);
    const video = (floor: 150000, weight: 4);

    test('is what a file asks, by its kind', () {
      expect(SizedMessageShares.claimOf(AttachmentKind.image, size: 4000000), (
        floor: ImageShrinking.floorBytes,
        weight: 1,
      ));
      expect(SizedMessageShares.claimOf(AttachmentKind.video, size: 9000000, durationMs: 10000), (
        floor: VideoShrinking.leastBytes(10000),
        weight: 4,
      ));
      expect(SizedMessageShares.claimOf(AttachmentKind.audio, size: 2400000, durationMs: 60000), (
        floor: AudioEncoding.leastBytes(60000),
        weight: 2,
      ));
      // What goes as it is asks its own size and nothing over it: a voice
      // message, recorded in the form it is sent in, among it.
      expect(SizedMessageShares.claimOf(AttachmentKind.document, size: 300), (floor: 300, weight: 0));
      expect(SizedMessageShares.claimOf(AttachmentKind.voice, size: 66000, durationMs: 15000), (
        floor: 66000,
        weight: 0,
      ));
      expect(SizedMessageShares.claimOf(AttachmentKind.image, size: 300000, contentType: 'image/gif'), (
        floor: 300000,
        weight: 0,
      ));
      // An animated WebP is re-encoded in a message with a size, so it asks as a photo does.
      expect(
        SizedMessageShares.claimOf(AttachmentKind.image, size: 300000, contentType: 'image/webp'),
        SizedMessageShares.claimOf(AttachmentKind.image, size: 300000),
      );
    });

    test('is the whole message for a file alone in it', () {
      expect(SizedMessageShares.ceilingOf(500000, settled: 0, own: photo), 500000);
    });

    test('is its floor and its weight of what the message has over the floors', () {
      // Two photos: half each.
      expect(SizedMessageShares.ceilingOf(500000, settled: 0, own: photo, waiting: [photo]), 250000);
      // A video beside two photos: four parts of six of the 270000 over the floors.
      expect(
        SizedMessageShares.ceilingOf(500000, settled: 0, own: video, waiting: [photo, photo]),
        150000 + 270000 * 4 ~/ 6,
      );
      expect(
        SizedMessageShares.ceilingOf(500000, settled: 0, own: photo, waiting: [video, photo]),
        40000 + 270000 ~/ 6,
      );
    });

    test('leaves every file still to be made its floor, and gives the last one all that is left', () {
      // Ten photos: the first may take its part, and the nine after keep theirs.
      final first = SizedMessageShares.ceilingOf(500000, settled: 0, own: photo, waiting: List.filled(9, photo));
      expect(first, 40000 + 100000 ~/ 10);
      // The last, the nine before made in 30000 each.
      expect(SizedMessageShares.ceilingOf(500000, settled: 270000, own: photo), 230000);
    });

    test('is its part of what there is when the message cannot hold even the floors', () {
      expect(SizedMessageShares.ceilingOf(100000, settled: 0, own: video, waiting: [photo, photo]), 65217);
      expect(SizedMessageShares.ceilingOf(100000, settled: 200000, own: photo), 0);
      // What goes as it is then gets less than it is, and fails for its size.
      expect(SizedMessageShares.ceilingOf(100000, settled: 90000, own: (floor: 20000, weight: 0)), lessThan(20000));
    });
  });
}
