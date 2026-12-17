import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:webtrit_phone/features/call/utils/frame_analysis_worker.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// The bytes of a PNG of width and height 0: the signature, an IHDR chunk (8-bit RGBA) and IEND.
Uint8List _emptyPng() {
  int crc32(List<int> bytes) {
    var crc = 0xFFFFFFFF;
    for (final byte in bytes) {
      crc ^= byte;
      for (var k = 0; k < 8; k++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
      }
    }
    return crc ^ 0xFFFFFFFF;
  }

  List<int> chunk(String type, List<int> data) {
    final typed = [...type.codeUnits, ...data];
    final length = ByteData(4)..setUint32(0, data.length);
    final crc = ByteData(4)..setUint32(0, crc32(typed));
    return [...length.buffer.asUint8List(), ...typed, ...crc.buffer.asUint8List()];
  }

  return Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // signature
    ...chunk('IHDR', [0, 0, 0, 0, 0, 0, 0, 0, 8, 6, 0, 0, 0]),
    ...chunk('IEND', []),
  ]);
}

/// Creates a solid-colour RGBA PNG of the given dimensions.
Uint8List _solidPng(int width, int height, {required int r, required int g, required int b, int a = 255}) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(r, g, b, a));
  return img.encodePng(image);
}

/// Returns the expected luma for a uniform r/g/b value (same formula as the
/// production code) so tests stay in sync with the threshold constant.
int _luma(int r, int g, int b) => (r * 299 + g * 587 + b * 114) ~/ 1000;

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  group('analyzeFrameInIsolate', () {
    test('returns true when there is nothing to see', () {
      final inputs = <String, Uint8List>{
        'empty bytes': Uint8List(0),
        'bytes that are not a valid image': Uint8List.fromList([0x00, 0x01, 0x02, 0x03]),
        'a fully transparent frame (no opaque pixels)': _solidPng(64, 64, r: 255, g: 255, b: 255, a: 0),
        // A PNG whose header says 0x0 and that carries no pixel data; the image package refuses to
        // encode an empty image, so its bytes are written here.
        'a 0x0 image (no pixels)': _emptyPng(),
      };
      for (final MapEntry(key: name, value: bytes) in inputs.entries) {
        expect(analyzeFrameInIsolate(bytes), isTrue, reason: name);
      }
    });

    test('a solid frame is black up to the luma threshold and not above it', () {
      // r=g=b=16 -> luma = (16*299 + 16*587 + 16*114) / 1000 = 16 <= 16; r=g=b=17 -> luma 17 > 16.
      expect(_luma(16, 16, 16), equals(16));
      expect(_luma(17, 17, 17), equals(17));
      final cases = <int, bool>{0: true, 16: true, 17: false, 255: false};
      for (final MapEntry(key: value, value: black) in cases.entries) {
        final png = _solidPng(64, 64, r: value, g: value, b: value);
        expect(analyzeFrameInIsolate(png), black, reason: 'r=g=b=$value');
      }
    });

    // Use a 100x1 image so step = max(1, 100/1200) = 1 and every pixel is
    // sampled, giving exact control over the ratio.
    test('a frame is black from 98% of opaque black pixels, not at 97%', () {
      for (final (blackPixels, black) in [(98, true), (97, false)]) {
        final image = img.Image(width: 100, height: 1, numChannels: 4);
        for (var x = 0; x < 100; x++) {
          final v = x < blackPixels ? 0 : 255;
          image.setPixel(x, 0, img.ColorRgba8(v, v, v, 255));
        }
        expect(analyzeFrameInIsolate(img.encodePng(image)), black, reason: '$blackPixels%');
      }
    });
  });
}
