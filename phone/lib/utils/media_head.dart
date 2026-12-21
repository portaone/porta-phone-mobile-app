import 'dart:math';
import 'dart:typed_data';

/// Reads [length] bytes of a file from [position], fewer where it ends:
/// what is not on the device yet is fetched by its range and kept.
typedef MediaHeadReader = Future<Uint8List?> Function(int position, int length);

/// Fetches and keeps the bytes of a file from [position], [length] of them,
/// asking only for what is not kept yet; answers whether all came.
typedef MediaHeadFiller = Future<bool> Function(int position, int length);

/// The head of a media file: the part a player needs to start at once from
/// the device, and from which the first frame of a video is cut - its index
/// and its first seconds of media.
///
/// A file of the ISO base media format (MP4, MOV, 3GP, M4A) holds its index
/// in one box, `moov`, either before its media (`mdat`) or after it - the
/// way phones and the app's own MMS videos write it. The head is then one
/// range from the start, the index and the first seconds, or two: the first
/// seconds from the start, and the index at the end. Any other file gets a
/// fixed number of bytes from its start.
///
/// It fetches by ranges, the fewest it can: the first [probeBytes] (which
/// tell the length and the layout), the index at the end where it is there,
/// and the rest of the first seconds.
class MediaHead {
  const MediaHead._();

  /// What is read first: enough for the boxes before the media and the
  /// header of the index of most files.
  static const probeBytes = 64 * 1024;

  /// How many seconds of media make the head: a player starts on about one
  /// to two seconds held, and the rest comes meanwhile.
  static const seconds = 3;

  /// The most bytes of media the head takes, whatever the seconds come to:
  /// a high bitrate does not make the head a large part of the file.
  static const maxMediaBytes = 1024 * 1024;

  /// The most an index is fetched for, before the media or after it: a
  /// longer one - or more than this after the media, where an index is
  /// looked for - is no index of a usual size, and the file gets
  /// [plainBytes], as one of no known layout. Hours of video fit an index of
  /// this size, and what a file says of itself must not decide how much is
  /// downloaded unasked.
  static const maxIndexBytes = 4 * 1024 * 1024;

  /// The bytes from the start taken of a file whose layout is not known.
  static const plainBytes = 512 * 1024;

  /// The most top-level boxes walked for the layout. A file holds a handful;
  /// a file with more is not of a usual layout, and gets [plainBytes].
  static const maxBoxes = 64;

  /// The types of box a file of the ISO base media format starts with.
  static const _firstBoxes = {'ftyp', 'styp', 'free', 'skip', 'wide', 'mdat', 'moov', 'pdin', 'uuid', 'junk'};

  /// Fetches the head of a file of [length] bytes, whose first bytes are
  /// [start] (at least the first [probeBytes] or the whole file), by [fill],
  /// reading the boxes it needs by [read]. Answers the ranges it fetched, as
  /// (start, end) pairs, for a log of counts and for tests; throws what [read]
  /// or [fill] throw, and [MediaHeadRangeNotFilled] where [fill] answers that
  /// a range did not come. A file whose boxes make no sense - sizes past its
  /// end, too many boxes - gets [plainBytes], as one of no known layout.
  static Future<List<(int, int)>> fetch({
    required Uint8List start,
    required int length,
    required MediaHeadReader read,
    required MediaHeadFiller fill,
  }) async {
    // A file no longer than the media a head may take is its own head: one
    // range rather than the layout first.
    final layout = length <= maxMediaBytes ? null : await _layout(start, length, read, fill);
    final ranges = <(int, int)>[];
    if (length <= maxMediaBytes) {
      ranges.add((0, length));
    } else if (layout == null) {
      ranges.add((0, min(length, plainBytes)));
    } else {
      var headEnd = min(length, layout.mediaStart + _mediaBytes(layout, length));
      final index = layout.index;
      final tail = _tailStart(index.$1);
      if (tail > headEnd) {
        // The index after the media: it and what follows it to the end,
        // which a player reads on to before it goes back to the media.
        ranges.add((tail, length));
      } else {
        headEnd = max(headEnd, index.$2);
      }
      ranges.insert(0, (0, headEnd));
    }
    for (final (from, to) in ranges) {
      if (to <= from) continue;
      if (!await fill(from, to - from)) throw const MediaHeadRangeNotFilled();
    }
    return ranges;
  }

  /// Where the range of an index at [index], after the media, starts: at
  /// the block of [tailAlign] bytes it lies in. AVFoundation reads an index
  /// at the end from such a boundary before it, a few kilobytes of media
  /// that would otherwise cost a request of their own.
  static int _tailStart(int index) => index - index % tailAlign;

  /// See [_tailStart].
  static const tailAlign = 64 * 1024;

  static int _mediaBytes(_Layout layout, int length) {
    final duration = layout.durationSeconds;
    final mediaLength = layout.mediaLength ?? (length - layout.mediaStart);
    if (duration == null || duration <= 0 || mediaLength <= 0) return maxMediaBytes;
    final perSecond = mediaLength / duration;
    // Bounded as a double first: a tiny stated duration makes it too large
    // for an int.
    return min(maxMediaBytes.toDouble(), perSecond * seconds).ceil();
  }

  /// Where the media starts, how long it is, where the index lies and how
  /// long the file plays; null when the file is not of the ISO base media
  /// format or its index was not found.
  static Future<_Layout?> _layout(Uint8List start, int length, MediaHeadReader read, MediaHeadFiller fill) async {
    if (start.length < 8 || !_firstBoxes.contains(_type(start, 4))) return null;

    int? mediaStart;
    int? mediaLength;
    (int, int)? index;
    var tailFetched = false;
    var position = 0;
    // Each box past the first read costs a read of its own; a file of more
    // boxes than a usual one holds is not walked to its end.
    var boxes = 0;
    while (position + 8 <= length) {
      if (++boxes > maxBoxes) return null;
      var header = _slice(start, position, 16);
      if (header == null) {
        // Past what was read first: only an index after the media is looked
        // for there, fetched whole with what follows it in one range.
        if (mediaStart == null || index != null) break;
        if (!tailFetched) {
          if (length - position > maxIndexBytes) break;
          final tail = _tailStart(position);
          if (!await fill(tail, length - tail)) return null;
          tailFetched = true;
        }
        header = await read(position, min(16, length - position));
        if (header == null || header.length < 8) break;
      }
      final box = _box(header, position, length);
      if (box == null) break;
      switch (box.type) {
        case 'mdat':
          mediaStart ??= box.payload;
          mediaLength ??= box.end - box.payload;
        case 'moov':
          index = (box.start, box.end);
      }
      if (index != null && mediaStart != null) break;
      position = box.end;
    }
    final found = index;
    if (found == null || found.$2 - found.$1 > maxIndexBytes) return null;

    // The length in time, from the first child of the index, `mvhd`.
    double? duration;
    final moovHeader = _slice(start, found.$1, 128) ?? await read(found.$1, min(128, found.$2 - found.$1));
    if (moovHeader != null) duration = _duration(moovHeader);
    return _Layout(
      mediaStart: mediaStart ?? found.$2,
      mediaLength: mediaLength,
      index: found,
      durationSeconds: duration,
    );
  }

  static Uint8List? _slice(Uint8List bytes, int from, int count) {
    if (from + 8 > bytes.length) return null;
    return Uint8List.sublistView(bytes, from, min(bytes.length, from + count));
  }

  static String _type(Uint8List bytes, int at) => String.fromCharCodes(bytes.sublist(at, at + 4));

  /// The box whose header is [header], found at [position] of a file of
  /// [length] bytes; null when it is not a box.
  static _Box? _box(Uint8List header, int position, int length) {
    final data = ByteData.sublistView(header);
    var size = data.getUint32(0);
    var headerSize = 8;
    if (size == 1) {
      if (header.length < 16) return null;
      size = data.getUint32(8) * 0x100000000 + data.getUint32(12);
      headerSize = 16;
    } else if (size == 0) {
      size = length - position;
    }
    // A 64-bit size past what an int holds reads as negative.
    if (size < headerSize) return null;
    final type = _type(header, 4);
    // Compared before it is added: a size near the largest int would wrap.
    final end = size > length - position ? length : position + size;
    return _Box(type: type, start: position, payload: position + headerSize, end: end);
  }

  /// The length in time stated by the `mvhd` box that opens the index whose
  /// first bytes are [moov]; null when it is not there.
  static double? _duration(Uint8List moov) {
    if (moov.length < 8 + 8 + 20) return null;
    final data = ByteData.sublistView(moov);
    final headerSize = data.getUint32(0) == 1 ? 16 : 8;
    final at = headerSize;
    if (moov.length < at + 8 || _type(moov, at + 4) != 'mvhd') return null;
    final version = moov[at + 8];
    final body = at + 12;
    final int timescale;
    final int duration;
    if (version == 1) {
      if (moov.length < body + 28) return null;
      timescale = data.getUint32(body + 16);
      duration = data.getUint32(body + 20) * 0x100000000 + data.getUint32(body + 24);
    } else {
      if (moov.length < body + 16) return null;
      timescale = data.getUint32(body + 8);
      duration = data.getUint32(body + 12);
    }
    if (timescale == 0 || duration == 0 || duration == 0xFFFFFFFF) return null;
    return duration / timescale;
  }
}

/// A range of the head did not come by the link it was asked by: the cache
/// answered that it could not fill it, which a link the core refuses looks
/// like, so it is tried again by a fresh link as a refused one is.
class MediaHeadRangeNotFilled implements Exception {
  const MediaHeadRangeNotFilled();

  @override
  String toString() => 'MediaHeadRangeNotFilled';
}

class _Box {
  const _Box({required this.type, required this.start, required this.payload, required this.end});

  final String type;
  final int start;
  final int payload;
  final int end;
}

class _Layout {
  const _Layout({required this.mediaStart, required this.index, this.mediaLength, this.durationSeconds});

  final int mediaStart;
  final int? mediaLength;
  final (int, int) index;
  final double? durationSeconds;
}
