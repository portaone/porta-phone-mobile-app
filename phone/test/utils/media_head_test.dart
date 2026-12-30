import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/utils/media_head.dart';

Uint8List _box(String type, List<int> payload) {
  final size = 8 + payload.length;
  return Uint8List.fromList([
    (size >> 24) & 0xff,
    (size >> 16) & 0xff,
    (size >> 8) & 0xff,
    size & 0xff,
    ...type.codeUnits,
    ...payload,
  ]);
}

int _aligned(int offset) => offset - offset % MediaHead.tailAlign;

List<int> _u32(int value) => [(value >> 24) & 0xff, (value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff];

/// An index whose `mvhd` states [seconds] at a timescale of 600, padded to [size] bytes.
Uint8List _moov({required double seconds, int size = 2000}) {
  final mvhd = _box('mvhd', [0, 0, 0, 0, ..._u32(0), ..._u32(0), ..._u32(600), ..._u32((seconds * 600).round())]);
  final pad = _box('free', List.filled(size - 8 - mvhd.length - 8, 0));
  return _box('moov', [...mvhd, ...pad]);
}

/// A file of [mediaBytes] of media lasting [seconds], its index before or after the media.
Uint8List _file({required int mediaBytes, required double seconds, required bool indexFirst, int moovSize = 2000}) {
  final ftyp = _box('ftyp', 'isom\x00\x00\x02\x00isomiso2'.codeUnits);
  final mdat = _box('mdat', List.filled(mediaBytes, 7));
  final moov = _moov(seconds: seconds, size: moovSize);
  return Uint8List.fromList(indexFirst ? [...ftyp, ...moov, ...mdat] : [...ftyp, ...mdat, ...moov]);
}

/// Runs [MediaHead.fetch] over [file] as the repository does: the first bytes read first, then
/// reads and fills over a store that counts what each asks for beyond what it holds.
Future<({List<(int, int)> ranges, List<(int, int)> fetched})> _fetch(Uint8List file) async {
  final held = List.filled(file.length, false);
  final fetched = <(int, int)>[];
  void take(int from, int to) {
    var at = from;
    while (at < to) {
      if (held[at]) {
        at++;
        continue;
      }
      final start = at;
      while (at < to && !held[at]) {
        held[at] = true;
        at++;
      }
      fetched.add((start, at));
    }
  }

  final first = min(file.length, MediaHead.probeBytes);
  take(0, first);
  final ranges = await MediaHead.fetch(
    start: Uint8List.sublistView(file, 0, first),
    length: file.length,
    read: (position, length) async {
      final end = min(file.length, position + length);
      take(position, end);
      return Uint8List.sublistView(file, position, end);
    },
    fill: (position, length) async {
      take(position, min(file.length, position + length));
      return true;
    },
  );
  return (ranges: ranges, fetched: fetched);
}

void main() {
  group('the head of a file of the ISO base media format', () {
    test('with its index at the end: the first seconds from the start and the index, by three requests', () async {
      // 10 MB of media over 40 s: 250 KB a second, 3 s are 750 KB.
      final file = _file(mediaBytes: 10 * 1000 * 1000, seconds: 40, indexFirst: false);
      final mdatPayload = 24 + 8;
      // From the block of 64 KB the index lies in, as AVFoundation reads it.
      final moovStart = _aligned(mdatPayload + 10 * 1000 * 1000);

      final head = await _fetch(file);

      expect(head.ranges, [(0, mdatPayload + 750000), (moovStart, file.length)]);
      // What tells the layout, the index at the end, then the rest of the first seconds.
      expect(head.fetched, [
        (0, MediaHead.probeBytes),
        (moovStart, file.length),
        (MediaHead.probeBytes, mdatPayload + 750000),
      ]);
    });

    test('with its index at the start: one range from the start, by two requests', () async {
      final file = _file(mediaBytes: 10 * 1000 * 1000, seconds: 40, indexFirst: true, moovSize: 100 * 1024);
      final mediaStart = 24 + 100 * 1024 + 8;

      final head = await _fetch(file);

      // The index is longer than the first read: the media is taken to run from where it ends to
      // the end of the file, the header of `mdat` counted, so 3 s come to one byte more.
      final headEnd = mediaStart - 8 + 750001;
      expect(head.ranges, [(0, headEnd)]);
      expect(head.fetched, [(0, MediaHead.probeBytes), (MediaHead.probeBytes, headEnd)]);
    });

    test('takes no more than the most bytes of media, however high the bitrate', () async {
      final file = _file(mediaBytes: 20 * 1000 * 1000, seconds: 10, indexFirst: false);

      final head = await _fetch(file);

      expect(head.ranges.first, (0, 32 + MediaHead.maxMediaBytes));
    });

    test('of a short file covers the index even where the first seconds reach it', () async {
      // 1 MB of media over 2 s and a long index after it: the first seconds reach into the index,
      // and the head is the whole file.
      final file = _file(mediaBytes: 1000 * 1000, seconds: 2, indexFirst: false, moovSize: 100 * 1024);

      final head = await _fetch(file);

      expect(head.ranges, [(0, file.length)]);

      // 900 KB over 3 s: the whole file is its head, one range after the first read.
      final small = _file(mediaBytes: 900 * 1000, seconds: 3, indexFirst: false);
      final smallHead = await _fetch(small);
      expect(smallHead.ranges, [(0, small.length)]);
      expect(smallHead.fetched, [(0, MediaHead.probeBytes), (MediaHead.probeBytes, small.length)]);
    });

    test('of a file shorter than the first read asks nothing more', () async {
      final file = _file(mediaBytes: 30 * 1000, seconds: 1, indexFirst: false);

      final head = await _fetch(file);

      expect(head.fetched, [(0, file.length)]);
    });

    test('with a box of a 64-bit size before the index', () async {
      final ftyp = _box('ftyp', 'isom\x00\x00\x02\x00'.codeUnits);
      const mediaBytes = 3 * 1000 * 1000;
      final mdatHeader = [0, 0, 0, 1, ...'mdat'.codeUnits, ..._u32(0), ..._u32(16 + mediaBytes)];
      final file = Uint8List.fromList([...ftyp, ...mdatHeader, ...List.filled(mediaBytes, 7), ..._moov(seconds: 30)]);
      final moovStart = _aligned(ftyp.length + 16 + mediaBytes);

      final head = await _fetch(file);

      expect(head.ranges, [(0, ftyp.length + 16 + 300000), (moovStart, file.length)]);
    });
  });

  group('a file whose layout is not known', () {
    test('gets a fixed share of its start', () async {
      final file = Uint8List.fromList(List.generate(2 * 1000 * 1000, (i) => i % 251));

      final head = await _fetch(file);

      expect(head.ranges, [(0, MediaHead.plainBytes)]);
    });

    test('with an index before the media too large to be one gets only its start', () async {
      final file = _file(
        mediaBytes: 3 * 1000 * 1000,
        seconds: 40,
        indexFirst: true,
        moovSize: MediaHead.maxIndexBytes + 1,
      );

      final head = await _fetch(file);

      expect(head.ranges, [(0, MediaHead.plainBytes)]);
      expect(head.fetched.every((range) => range.$2 <= MediaHead.plainBytes), isTrue);

      // The largest that still is one is taken whole, with the first seconds.
      final usual = await _fetch(
        _file(mediaBytes: 3 * 1000 * 1000, seconds: 40, indexFirst: true, moovSize: MediaHead.maxIndexBytes),
      );
      expect(usual.ranges.single.$2, greaterThan(MediaHead.maxIndexBytes));
    });

    test('with an index after the media too large to be one gets only its start and the media guess', () async {
      // Past the media more than an index could be: not fetched.
      final ftyp = _box('ftyp', 'isom\x00\x00\x02\x00'.codeUnits);
      final mdat = _box('mdat', List.filled(100 * 1000, 7));
      final file = Uint8List.fromList([...ftyp, ...mdat, ...List.filled(MediaHead.maxIndexBytes + 10, 0)]);

      final head = await _fetch(file);

      expect(head.ranges, [(0, MediaHead.plainBytes)]);
      expect(head.fetched.every((range) => range.$2 <= MediaHead.plainBytes), isTrue);
    });
  });

  group('a file it cannot make sense of gets a fixed share of its start, with no error', () {
    final ftyp = _box('ftyp', 'isom\x00\x00\x02\x00'.codeUnits);
    const length = 2 * 1000 * 1000;

    Uint8List padded(List<int> head) => Uint8List.fromList([...head, ...List.filled(length - head.length, 0)]);

    test('a box of size zero runs to the end', () async {
      final file = padded([...ftyp, ..._u32(0), ...'mdat'.codeUnits]);

      expect((await _fetch(file)).ranges, [(0, MediaHead.plainBytes)]);
    });

    test('a box shorter than its own header', () async {
      final file = padded([...ftyp, ..._u32(4), ...'mdat'.codeUnits]);

      expect((await _fetch(file)).ranges, [(0, MediaHead.plainBytes)]);
    });

    test('a 64-bit header cut short by the end of the first read', () async {
      final start = MediaHead.probeBytes - 12;
      final file = padded([
        ..._u32(start),
        ...'ftyp'.codeUnits,
        ...List.filled(start - 8, 0),
        ..._u32(1),
        ...'mdat'.codeUnits,
        ..._u32(0),
      ]);

      expect((await _fetch(file)).ranges, [(0, MediaHead.plainBytes)]);
    });

    test('a 64-bit size past the end of the file, and one past what an int holds', () async {
      for (final high in [0x7FFFFFFF, 0xFFFFFFFF]) {
        final file = padded([...ftyp, ..._u32(1), ...'mdat'.codeUnits, ..._u32(high), ..._u32(0xFFFFFFFF)]);

        expect((await _fetch(file)).ranges, [(0, MediaHead.plainBytes)]);
      }
    });

    test('a great many boxes after the media: the walk is bounded, by boxes and by reads', () async {
      final mdat = _box('mdat', List.filled(1500 * 1000, 7));
      final free = _box('free', const []);
      final count = (MediaHead.maxIndexBytes - 1000) ~/ free.length;
      final file = Uint8List.fromList([...ftyp, ...mdat, for (var i = 0; i < count; i++) ...free]);
      var reads = 0;

      final ranges = await MediaHead.fetch(
        start: Uint8List.sublistView(file, 0, MediaHead.probeBytes),
        length: file.length,
        read: (position, length) async {
          reads++;
          return Uint8List.sublistView(file, position, min(file.length, position + length));
        },
        fill: (position, length) async => true,
      );

      expect(ranges, [(0, MediaHead.plainBytes)]);
      expect(reads, lessThanOrEqualTo(MediaHead.maxBoxes));
    });
  });

  test('a range that does not come fails the head with an error of its own', () async {
    final file = _file(mediaBytes: 1000 * 1000, seconds: 10, indexFirst: false);
    await expectLater(
      MediaHead.fetch(
        start: Uint8List.sublistView(file, 0, MediaHead.probeBytes),
        length: file.length,
        read: (position, length) async => Uint8List.sublistView(file, position, min(file.length, position + length)),
        fill: (position, length) async => false,
      ),
      throwsA(isA<MediaHeadRangeNotFilled>()),
    );
  });
}
