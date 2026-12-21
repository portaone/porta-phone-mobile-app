import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'package:fast_thumbhash/fast_thumbhash.dart';
import 'package:image/image.dart' as img;

/// The preview of a picture a message carries beside its file: a thumbhash,
/// some twenty bytes as base64, that draws as a blur of the picture's
/// colours while the thumbnail itself is on its way.
abstract final class AttachmentPreview {
  /// The most a side of the picture handed to the encoder may be.
  static const _encoderSide = 100;

  /// The preview of the JPEG [thumbnail], or null when it cannot be read: a
  /// preview is a decoration, and a message goes without one.
  static Future<String?> of(Uint8List thumbnail) {
    // Decoding is plain Dart: kept off the isolate that draws.
    return Isolate.run(() => _encode(thumbnail));
  }

  static String? _encode(Uint8List thumbnail) {
    try {
      final decoded = img.decodeJpg(thumbnail);
      if (decoded == null) return null;
      final wide = decoded.width >= decoded.height;
      final small = img.copyResize(
        decoded,
        width: wide ? _encoderSide : null,
        height: wide ? null : _encoderSide,
        interpolation: img.Interpolation.average,
      );
      final rgba = small.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
      return base64.encode(rgbaToThumbHash(small.width, small.height, rgba));
    } catch (_) {
      return null;
    }
  }

  /// What [preview] draws as, or null when it is not a thumbhash: what a
  /// sender put there is not trusted to be one.
  static ImageProvider? imageOf(String? preview) {
    if (preview == null || preview.isEmpty) return null;
    try {
      return ThumbHash.fromBase64(preview).toImage();
    } catch (_) {
      return null;
    }
  }
}
