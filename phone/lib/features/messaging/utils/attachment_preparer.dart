import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:just_audio/just_audio.dart';

import 'package:webtrit_phone/extensions/audio_player_extension.dart';
import 'package:webtrit_phone/features/messaging/models/animated_picture.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_checks.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shares.dart';
import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/utils/platform_info.dart';

import 'audio_compressor.dart';
import 'thumbhash.dart';
import 'video_compressor.dart';

/// A file could not be read or written: preparing it again gives the same.
class AttachmentNotPrepared implements Exception {
  const AttachmentNotPrepared(this.reason);

  /// The file cannot be made small enough for the part of its message it
  /// may take ([AttachmentTarget.ceiling]).
  static const tooLarge = AttachmentNotPrepared(OutboxAttachment.tooLargeFailure);

  /// The platform read the sound and could not convert it for a message
  /// that carries sound only converted.
  static const notConverted = AttachmentNotPrepared(OutboxAttachment.notConvertedFailure);

  final String reason;

  /// The [OutboxAttachment.failure] the row of the file is given: [reason]
  /// where it is one a row keeps, else that the file could not be prepared.
  String get rowFailure => switch (reason) {
    OutboxAttachment.tooLargeFailure || OutboxAttachment.notConvertedFailure => reason,
    _ => OutboxAttachment.notPreparedFailure,
  };

  @override
  String toString() => 'AttachmentNotPrepared($reason)';
}

/// What is known of a picked file before any work is done on it.
class AttachmentFacts {
  const AttachmentFacts({this.width, this.height, this.durationMs, this.contentType});

  /// The display size, after rotation; null for what has none.
  final int? width;
  final int? height;

  /// Null for what does not last.
  final int? durationMs;

  /// Of a picture that moves, the type it is sent under as it came, told by
  /// its bytes ([AnimatedPicture.contentTypeOf]); null for a picture that
  /// is re-encoded, and for what is not a picture.
  final String? contentType;
}

/// Preparing was called off by who started it.
class AttachmentPreparingCancelled implements Exception {
  const AttachmentPreparingCancelled();

  @override
  String toString() => 'AttachmentPreparingCancelled()';
}

/// What preparing a file made: files in the folder it was told to write to,
/// and what is known of them.
class PreparedAttachment {
  const PreparedAttachment({
    required this.file,
    required this.contentType,
    this.width,
    this.height,
    this.durationMs,
    this.preview,
    this.thumbnail,
    this.thumbnailWidth,
    this.thumbnailHeight,
    this.extension,
  });

  /// The file to upload: the source converted, or the source itself for
  /// what is sent as it is.
  final File file;
  final String contentType;

  /// The extension the name of [file] takes where preparing changed its
  /// format and the picked name would say another: a sound converted for a
  /// message with a size is AAC in an MP4 container, whatever it was picked
  /// as. Null keeps the picked name.
  final String? extension;

  /// The display size of [file], after rotation; null where it has none.
  final int? width;
  final int? height;

  /// How long [file] lasts; null where it does not, or was not measured.
  final int? durationMs;

  /// A thumbhash of the picture; null where none was made.
  final String? preview;

  /// A JPEG of at most [AttachmentPreparer.thumbnailMaxBytes], or null.
  final File? thumbnail;
  final int? thumbnailWidth;
  final int? thumbnailHeight;

  /// The name [file] goes under when it was picked as [picked]: [extension]
  /// in place of its own. Null where the picked name stands.
  String? renamedFrom(String? picked) {
    final extension = this.extension;
    if (picked == null || extension == null) return null;
    final dot = picked.lastIndexOf('.');
    return '${dot > 0 ? picked.substring(0, dot) : picked}.$extension';
  }
}

/// Makes of a picked file the file that is sent, and its thumbnail: the one
/// place a kind of attachment is read and converted. A picture goes through
/// `flutter_image_compress`, the platform's own decoders (a HEIC photo
/// included) and encoder, pixels turned upright; a video through
/// [VideoCompressor]; a voice message is recorded
/// in its final form, and audio, documents, contacts and files are sent as
/// they are - but for a picked sound in a message with a size
/// ([AttachmentTarget.ceiling]), which always goes through
/// [AudioCompressor]: such a message carries sound in one form only.
class AttachmentPreparer {
  const AttachmentPreparer({
    VideoCompressor video = const VideoCompressor(),
    AudioCompressor audio = const AudioCompressor(),
  }) : _video = video,
       _audio = audio;

  final VideoCompressor _video;
  final AudioCompressor _audio;

  /// How many times a video is converted at most to bring it under its
  /// ceiling: each try is the whole conversion again.
  static const videoTries = 3;

  /// What the next try of a video aims under the ceiling by: the size made
  /// follows the bitrate asked only roughly.
  static const _videoRetryMargin = 0.9;

  /// What the core takes as a thumbnail at most.
  static const thumbnailMaxBytes = 64 * 1024;

  /// About how long the longest side of a thumbnail is.
  static const thumbnailSide = 320;

  static const _thumbnailQualities = [70, 50, 35, 20];

  /// The power of two a picture is decoded at before it is scaled from
  /// [from] pixels to [to]: the largest that leaves the scaling under twice.
  ///
  /// On Android the plugin decodes a picture whole and scales it in one
  /// bilinear step, which turns fine detail (fur, grass, text) into noise as
  /// soon as the step is more than twice, and the noise costs bytes as well.
  /// A decoder that halves while it decodes averages the pixels properly.
  static int decodeSampleSize({required int from, required int to}) {
    var sample = 1;
    while (to > 0 && from / (sample * 2) >= to) {
      sample *= 2;
    }
    return sample;
  }

  /// A JPEG quality on the common scale - the one Android's encoder takes,
  /// and the one the core's settings and the steps of a picture are given in
  /// - against the quality that makes a file of the same size with the
  /// encoder of iOS, which at one number makes a file 1.2 to 2 times larger.
  ///
  /// Measured from 40 to 80 only: ten photos of phones, an iPhone XS on iOS
  /// 18.7 against the encoder of an Android emulator, the sizes matched by
  /// their median. Under 40 and over 80 nothing was measured, and the line is
  /// carried on to 0 and to 100.
  static const _iosQualities = [(0, 0), (40, 30), (50, 34), (60, 40), (70, 46), (80, 55), (100, 100)];

  /// The quality to hand to the encoder of iOS for [quality] on the common
  /// scale: straight between the measured points of [_iosQualities].
  static int iosQualityFor(int quality) {
    final asked = quality.clamp(0, 100);
    for (var i = 1; i < _iosQualities.length; i++) {
      final (from, fromGiven) = _iosQualities[i - 1];
      final (to, toGiven) = _iosQualities[i];
      if (asked <= to) return (fromGiven + (toGiven - fromGiven) * (asked - from) / (to - from)).round();
    }
    return asked;
  }

  /// Reads what the platform can tell of [source] of [kind] without
  /// converting it: asked at the pick, so a file the platform cannot read is
  /// refused there and not in the middle of sending. Throws
  /// [AttachmentNotPrepared] for such a file.
  Future<AttachmentFacts> inspect(AttachmentKind kind, File source) async {
    switch (kind) {
      case AttachmentKind.image:
        final (width, height) = await _size(source);
        return AttachmentFacts(width: width, height: height, contentType: await _animationOf(source));
      case AttachmentKind.video:
        final facts = await _video.inspect(source);
        return AttachmentFacts(width: facts.width, height: facts.height, durationMs: facts.durationMs);
      case AttachmentKind.audio || AttachmentKind.voice:
        return AttachmentFacts(durationMs: await _audioDurationMs(source));
      default:
        return const AttachmentFacts();
    }
  }

  /// Whether a picked sound can be converted for a message with a size:
  /// asked at the pick, where one that cannot is refused.
  Future<bool> canConvertSound(File source) => _audio.reads(source);

  /// How long a sound lasts, as the platform's own player reads it; null when
  /// the player opens the file and cannot tell.
  Future<int?> _audioDurationMs(File source) async {
    final player = AudioPlayer();
    try {
      final duration = await player.setFilePath(source.path);
      return duration?.inMilliseconds;
    } catch (e) {
      throw AttachmentNotPrepared('audio_not_read: $e');
    } finally {
      await player.stopAndDispose();
    }
  }

  /// Prepares [source] of [kind] into [folder], compressed as [target] says.
  /// [contentType] is what is known of a file sent as it is. A stage that
  /// takes long tells how far it is through [onProgress], 0 to 1, and is
  /// called off when [cancel] completes. Throws [AttachmentNotPrepared] for a
  /// file that cannot be prepared at all.
  Future<PreparedAttachment> prepare(
    AttachmentKind kind,
    File source,
    Directory folder, {
    required AttachmentTarget target,
    String? contentType,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  }) {
    final ceiling = target.ceiling;
    return switch (kind) {
      AttachmentKind.image => _picture(source, folder, target.image, ceiling),
      AttachmentKind.video => _videoFile(source, folder, target.video, ceiling, onProgress, cancel),
      // A voice message is in its final form already, and is only measured.
      _ when ceiling != null && AttachmentChecks.isConvertedOnly(kind, sized: true) => _sound(
        source,
        folder,
        ceiling,
        onProgress,
        cancel,
      ),
      _ => _asItIs(source, contentType, ceiling),
    };
  }

  /// A file that is sent as it came; where its message has a size, measured
  /// against its part of it.
  Future<PreparedAttachment> _asItIs(File source, String? contentType, int? ceiling) async {
    if (ceiling != null && await source.length() > ceiling) throw AttachmentNotPrepared.tooLarge;
    return PreparedAttachment(file: source, contentType: contentType ?? 'application/octet-stream');
  }

  /// A picked sound for a message with a size: always converted, into
  /// `prepared.m4a` at the first step of [AudioEncoding.steps] whose file
  /// fits, however small it came - what goes is then of the one form made
  /// for such a message. A sound the platform cannot convert is not sent.
  Future<PreparedAttachment> _sound(
    File source,
    Directory folder,
    int ceiling,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  ) async {
    final durationMs = await _audioDurationMs(source);
    final first = durationMs == null ? null : AudioEncoding.fitting(bytes: ceiling, durationMs: durationMs);
    if (first == null) throw AttachmentNotPrepared.tooLarge;

    await folder.create(recursive: true);
    final target = File('${folder.path}/prepared.m4a');
    for (final step in AudioEncoding.steps.skip(AudioEncoding.steps.indexOf(first))) {
      final file = await _audio.compress(source, target, step, onProgress: onProgress, cancel: cancel);
      // What was made is measured, not counted from what was asked for.
      if (await file.length() <= ceiling) {
        return PreparedAttachment(file: file, contentType: 'audio/mp4', durationMs: durationMs, extension: 'm4a');
      }
    }
    if (await target.exists()) await target.delete();
    throw AttachmentNotPrepared.tooLarge;
  }

  /// A video is converted into `prepared.mp4`; its thumbnail is made of one
  /// of its frames, the way a picture's is made of the picture.
  Future<PreparedAttachment> _videoFile(
    File source,
    Directory folder,
    VideoEncoding encoding,
    int? ceiling,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  ) async {
    await folder.create(recursive: true);

    final target = File('${folder.path}/prepared.mp4');
    final file = ceiling == null
        ? await _video.compress(source, target, encoding, onProgress: onProgress, cancel: cancel)
        : await _videoUnder(ceiling, source, target, onProgress, cancel);
    // What was made is measured, not taken from what was asked for.
    final facts = await _video.inspect(file);

    final frame = await _video.frame(file, folder);
    final File thumbnail;
    try {
      thumbnail = await _thumbnail(frame, File('${folder.path}/thumbnail.jpg'), wide: facts.width >= facts.height);
    } finally {
      if (await frame.exists()) await frame.delete();
    }
    final (thumbnailWidth, thumbnailHeight) = await _size(thumbnail);

    return PreparedAttachment(
      file: file,
      contentType: 'video/mp4',
      width: facts.width,
      height: facts.height,
      durationMs: facts.durationMs,
      preview: await _preview(thumbnail),
      thumbnail: thumbnail,
      thumbnailWidth: thumbnailWidth,
      thumbnailHeight: thumbnailHeight,
    );
  }

  /// A video for a message with a size: the bitrates and the frame counted
  /// from [ceiling] and how long it lasts, no space kept for the index, the
  /// sound small and of one channel. The file made is measured, and while it
  /// is over, converted again aiming lower, [videoTries] times at most.
  Future<File> _videoUnder(
    int ceiling,
    File source,
    File target,
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  ) async {
    final durationMs = (await _video.inspect(source)).durationMs;
    var aim = ceiling;
    for (var attempt = 0; attempt < videoTries; attempt++) {
      final encoding = VideoShrinking.fitting(bytes: aim, durationMs: durationMs);
      if (encoding == null) break;
      final file = await _video.compress(
        source,
        target,
        encoding,
        onProgress: onProgress,
        cancel: cancel,
        fastStart: false,
        sound: AudioEncoding.ofBitrate(encoding.audioBitrate),
      );
      final made = await file.length();
      if (made <= ceiling) return file;
      // As much lower as the file came out over, and a little more.
      aim = (aim * (ceiling / made) * _videoRetryMargin).floor();
    }
    if (await target.exists()) await target.delete();
    throw AttachmentNotPrepared.tooLarge;
  }

  /// The thumbhash of [thumbnail]; a message goes without one when it
  /// cannot be made.
  Future<String?> _preview(File thumbnail) async {
    try {
      return await AttachmentPreview.of(await thumbnail.readAsBytes());
    } catch (_) {
      return null;
    }
  }

  /// The thumbnail of a picture received with none, made into [target] the
  /// way one is made before sending; null when the platform cannot read the
  /// picture. Throws only on a failure that may pass, such as a full disk.
  Future<File?> thumbnailOfPicture(File source, File target) async {
    final flattened = File('${target.path}.opaque.png');
    try {
      final opaque = await _opaque(source, flattened, maxSide: AttachmentPreparer.thumbnailSide * 2);
      final wide = await _isWide(opaque, File('${target.path}.probe.jpg'));
      return await _thumbnail(opaque, target, wide: wide);
    } on AttachmentNotPrepared {
      return null;
    } finally {
      if (await flattened.exists()) await flattened.delete();
    }
  }

  /// The thumbnail of a video received with none, made into [target] of a
  /// frame read by its [link] without fetching the file; null when no frame
  /// could be read. The frame is written beside [target] and removed.
  Future<File?> thumbnailOfVideoLink(Uri link, File target) async {
    final folder = Directory('${target.path}.frame');
    try {
      await folder.create(recursive: true);
      final frame = await _video.frameFromLink(link, folder);
      return await thumbnailOfPicture(frame, target);
    } on AttachmentNotPrepared {
      return null;
    } finally {
      if (await folder.exists()) await folder.delete(recursive: true);
    }
  }

  /// The thumbnail of a video received with none whose file is on the device,
  /// made into [target] of its first frame; null when no frame could be read.
  /// The frame is written beside [target] and removed.
  Future<File?> thumbnailOfVideo(File source, File target) async {
    final folder = Directory('${target.path}.frame');
    try {
      await folder.create(recursive: true);
      final frame = await _video.frame(source, folder);
      return await thumbnailOfPicture(frame, target);
    } on AttachmentNotPrepared {
      return null;
    } finally {
      if (await folder.exists()) await folder.delete(recursive: true);
    }
  }

  /// Whether [source] is wider than tall as it is shown. The plugin takes a
  /// least size for each side of the picture as it is shown, not a most for
  /// the longest: to say "the longest side is N" the orientation has to be
  /// known first. A tiny copy made by the same plugin into [probe] tells it,
  /// turned upright the same way the real ones will be.
  Future<bool> _isWide(File source, File probe) async {
    final made = await _compress(source, probe, minWidth: 32, minHeight: 32, quality: 10);
    try {
      final (probeWidth, probeHeight) = await _size(made);
      return probeWidth >= probeHeight;
    } finally {
      if (await made.exists()) await made.delete();
    }
  }

  Future<PreparedAttachment> _picture(File source, Directory folder, ImageEncoding encoding, int? ceiling) async {
    await folder.create(recursive: true);

    // Everything made of the picture is a JPEG, which keeps no transparency:
    // made of a copy with white under what was transparent. A moving picture
    // that goes as it came keeps its own file, and only its thumbnail is so.
    final flattened = File('${folder.path}/opaque.png');
    try {
      final opaque = await _opaque(
        source,
        flattened,
        maxSide: math.max(encoding.maxSide, ImageShrinking.steps.first.maxSide),
      );
      return await _pictureOf(source, opaque, folder, encoding, ceiling);
    } finally {
      if (await flattened.exists()) await flattened.delete();
    }
  }

  /// [_picture] of [source], whatever is compressed being made of [opaque]:
  /// [source] itself, or its copy with nothing transparent in it.
  Future<PreparedAttachment> _pictureOf(
    File source,
    File opaque,
    Directory folder,
    ImageEncoding encoding,
    int? ceiling,
  ) async {
    final wide = await _isWide(opaque, File('${folder.path}/probe.jpg'));

    final File file;
    final String contentType;
    final animation = await _animationOf(source);
    // An animation survives no re-encoding: it is sent as it came. In a
    // message with a size, only one a mobile operator is known to carry is.
    final asItCame = animation != null && (ceiling == null || AnimatedPicture.goesAsItCameWithSize(animation))
        ? animation
        : null;
    if (asItCame != null) {
      if (ceiling != null && await source.length() > ceiling) throw AttachmentNotPrepared.tooLarge;
      file = source;
      contentType = asItCame;
    } else {
      final target = File('${folder.path}/prepared.jpg');
      file = ceiling == null
          ? await _compressTo(opaque, target, encoding, wide: wide)
          : await _pictureUnder(ceiling, opaque, target, wide: wide);
      contentType = 'image/jpeg';
    }
    final (width, height) = await _size(file);

    final thumbnail = await _thumbnail(opaque, File('${folder.path}/thumbnail.jpg'), wide: wide);
    final (thumbnailWidth, thumbnailHeight) = await _size(thumbnail);

    return PreparedAttachment(
      file: file,
      contentType: contentType,
      width: width,
      height: height,
      preview: await _preview(thumbnail),
      thumbnail: thumbnail,
      thumbnailWidth: thumbnailWidth,
      thumbnailHeight: thumbnailHeight,
    );
  }

  Future<File> _compressTo(File source, File target, ImageEncoding encoding, {required bool wide}) {
    return _compress(
      source,
      target,
      minWidth: wide ? encoding.maxSide : 1,
      minHeight: wide ? 1 : encoding.maxSide,
      quality: encoding.quality,
    );
  }

  /// A picture for a message with a size: the first of
  /// [ImageShrinking.tries] whose file is within [ceiling]. Pictures differ
  /// twice either way in what one step makes of them, so every file made is
  /// measured; the walk begins at the first try that could fit at all.
  Future<File> _pictureUnder(int ceiling, File source, File target, {required bool wide}) async {
    int longestSide;
    try {
      final (width, height) = await _size(source);
      longestSide = math.max(width, height);
    } on AttachmentNotPrepared {
      // A format this header reader does not know: taken for a large one.
      longestSide = ImageShrinking.steps.first.maxSide;
    }
    final first = ImageShrinking.firstTryFor(bytes: ceiling, longestSide: longestSide);
    final made = await stepWithin(
      ceiling,
      ImageShrinking.tries.skip(first),
      (step) async => (await _compressTo(source, target, step, wide: wide)).length(),
    );
    if (made == null) {
      if (await target.exists()) await target.delete();
      throw AttachmentNotPrepared.tooLarge;
    }
    return target;
  }

  /// The first of [steps] of which [bytesAt] - which makes the file - makes
  /// at most [ceiling] bytes; null when none does. The file of the step
  /// answered is the one made last.
  static Future<T?> stepWithin<T>(int ceiling, Iterable<T> steps, Future<int> Function(T step) bytesAt) async {
    for (final step in steps) {
      if (await bytesAt(step) <= ceiling) return step;
    }
    return null;
  }

  /// The thumbnail at the first quality that brings it under the core's limit.
  Future<File> _thumbnail(File source, File target, {required bool wide}) async {
    const side = AttachmentPreparer.thumbnailSide;
    for (final quality in _thumbnailQualities) {
      final thumbnail = await _compress(
        source,
        target,
        minWidth: wide ? side : 1,
        minHeight: wide ? 1 : side,
        quality: quality,
      );
      if (await thumbnail.length() <= AttachmentPreparer.thumbnailMaxBytes) return thumbnail;
    }
    throw const AttachmentNotPrepared('thumbnail_too_large');
  }

  Future<File> _compress(
    File source,
    File target, {
    required int minWidth,
    required int minHeight,
    required int quality,
  }) async {
    try {
      final written = await FlutterImageCompress.compressAndGetFile(
        source.path,
        target.path,
        minWidth: minWidth,
        minHeight: minHeight,
        // Every picture the app makes goes through here: the picture itself,
        // the steps it goes down by, the thumbnail and the probe.
        quality: PlatformInfo.isIOS ? iosQualityFor(quality) : quality,
        inSampleSize: await _sampleSize(source, minWidth, minHeight),
      );
      if (written == null) throw const AttachmentNotPrepared('not_decoded');
      return File(written.path);
    } on AttachmentNotPrepared {
      rethrow;
    } catch (e) {
      throw AttachmentNotPrepared('$e');
    }
  }

  Future<int> _sampleSize(File source, int minWidth, int minHeight) async {
    final int width, height;
    try {
      (width, height) = await _size(source);
    } on AttachmentNotPrepared {
      // A format this header reader does not know may still be one the
      // plugin decodes: it then scales in one step, without the sampled decode.
      return 1;
    }
    // A least size of 1 on one side asks for the longest side; least sizes
    // on both sides are met by the shorter one.
    final from = minWidth > 1 && minHeight > 1 ? math.min(width, height) : math.max(width, height);
    return AttachmentPreparer.decodeSampleSize(from: from, to: math.max(minWidth, minHeight));
  }

  /// How much of the head of a file [mayBeTransparent] reads.
  static const _transparencyHeadLength = 32;

  /// Whether the picture whose file begins with [head] may have pixels that
  /// are not opaque, as far as its head tells: a PNG with an alpha channel
  /// or a palette, a GIF, a WebP that says it has alpha or is lossless. A
  /// JPEG, a HEIC and anything else has none. One that may is not always so;
  /// treated as transparent it only costs the work.
  static bool mayBeTransparent(List<int> head) {
    bool at(int offset, List<int> bytes) {
      if (head.length < offset + bytes.length) return false;
      for (var i = 0; i < bytes.length; i++) {
        if (head[offset + i] != bytes[i]) return false;
      }
      return true;
    }

    // PNG: the kind of its colours is the tenth byte of its first chunk.
    if (at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return head.length > 25 && const [3, 4, 6].contains(head[25]);
    }
    // GIF87a, GIF89a.
    if (at(0, const [0x47, 0x49, 0x46, 0x38])) return true;
    // WebP: RIFF....WEBP, then the first chunk says how it is stored.
    if (at(0, const [0x52, 0x49, 0x46, 0x46]) && at(8, const [0x57, 0x45, 0x42, 0x50])) {
      if (at(12, const [0x56, 0x50, 0x38, 0x4C])) return true; // VP8L, lossless
      if (at(12, const [0x56, 0x50, 0x38, 0x58])) return head.length > 20 && head[20] & 0x10 != 0; // VP8X, alpha
    }
    return false;
  }

  /// [source] itself, or, where it may be transparent ([mayBeTransparent]),
  /// a copy of it written to [flattened] with white under its pixels, no
  /// longer than [maxSide] on its longest side.
  ///
  /// The platform's JPEG writers are handed a picture as it is, and what is
  /// transparent comes out as they happen to fill it: black on Android, so a
  /// logo or a signature drawn in dark lines arrives as a black rectangle.
  /// A picture this cannot read is left to the platform's reader, as before.
  Future<File> _opaque(File source, File flattened, {required int maxSide}) async {
    final head = await source
        .openRead(0, _transparencyHeadLength)
        .fold<List<int>>([], (all, chunk) => all..addAll(chunk));
    if (!mayBeTransparent(head)) return source;

    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    ui.Picture? picture;
    ui.Image? flat;
    try {
      buffer = await ui.ImmutableBuffer.fromFilePath(source.path);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final longest = math.max(descriptor.width, descriptor.height);
      final scale = longest > maxSide ? maxSide / longest : 1.0;
      codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (descriptor.width * scale).round()),
        targetHeight: math.max(1, (descriptor.height * scale).round()),
      );
      image = (await codec.getNextFrame()).image;

      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src)
        ..drawImage(image, ui.Offset.zero, ui.Paint());
      picture = recorder.endRecording();
      flat = await picture.toImage(image.width, image.height);
      final bytes = await flat.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return source;
      await flattened.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes), flush: true);
      return flattened;
    } catch (_) {
      return source;
    } finally {
      flat?.dispose();
      picture?.dispose();
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// The size of a picture from its header, without decoding its pixels.
  Future<(int, int)> _size(File file) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final size = (descriptor.width, descriptor.height);
      descriptor.dispose();
      buffer.dispose();
      return size;
    } catch (e) {
      throw AttachmentNotPrepared('size_not_read: $e');
    }
  }

  /// The content type [file] goes under as it came where it is a picture
  /// that moves, told by the head of the file; null for any other.
  Future<String?> _animationOf(File file) async {
    final head = await file
        .openRead(0, AnimatedPicture.headLength)
        .fold<List<int>>([], (all, chunk) => all..addAll(chunk));
    return AnimatedPicture.contentTypeOf(head);
  }
}
