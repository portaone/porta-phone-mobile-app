import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:v_video_compressor/v_video_compressor.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';
import 'package:webtrit_phone/models/models.dart';

import 'attachment_preparer.dart' show AttachmentNotPrepared, AttachmentPreparingCancelled;

final _logger = Logger('VideoCompressor');

/// What the platform tells of a video file.
class VideoFacts {
  const VideoFacts({required this.width, required this.height, required this.durationMs});

  /// The display size, after rotation.
  final int width;
  final int height;
  final int durationMs;
}

/// Converts a video before it is sent, and reads what is known of one: the
/// one place the app talks to the `v_video_compressor` plugin (Media3
/// Transformer on Android, an AVFoundation reader and writer on iOS), so the
/// plugin can be replaced without touching who asks.
///
/// The app builds the plugin from a fork of its own (`dependency_overrides`
/// in `pubspec.yaml`): the published one applies neither the sound's
/// settings on either platform nor, on iOS, the frame asked for a video
/// taken upright. With the fork both platforms make the frame, the bitrates
/// of the picture and the sound, the sample rate and the channels that are
/// asked here.
///
/// What the plugin was found to do, and what this class does about it:
/// - sizes are given and taken in display orientation, after rotation.
///   Android keeps the rotation as a mark on the file; iOS writes the
///   picture upright with no mark. Both are shown upright;
/// - a failure comes back as no result, not as an error: it is one here;
/// - after a cancel the plugin's own call never completes on Android (on
///   iOS it answers no result), and there a partial file stays behind: the
///   call made here completes by itself, and the folder the plugin wrote to
///   is removed;
/// - progress ends a little short of the end on Android;
/// - not told which, it chooses the codec of the picture itself, and takes
///   H.265 for a small frame: H.264 is always asked for here;
/// - with fast start, on Android the file keeps up to 400 KB of empty space
///   at its start for its index: nothing beside megabytes, most of a file
///   for a message with a size limit, which asks without fast start. iOS
///   writes the index first with nothing kept and does not read the flag.
class VideoCompressor {
  const VideoCompressor({VVideoCompressor Function() plugin = VVideoCompressor.new}) : _plugin = plugin;

  final VVideoCompressor Function() _plugin;

  /// The longest side of the frame a thumbnail is made from: enough for the
  /// thumbnail, and far from a frame of the full size.
  static const frameSide = 640;

  /// Reads the size and the length of [source]. Throws
  /// [AttachmentNotPrepared] for a file the platform does not read as a
  /// video.
  Future<VideoFacts> inspect(File source) async {
    final VVideoInfo? info;
    try {
      info = await _plugin().getVideoInfo(source.path);
    } catch (e) {
      throw AttachmentNotPrepared('video_not_read: $e');
    }
    if (info == null || info.width <= 0 || info.height <= 0) throw const AttachmentNotPrepared('video_not_read');
    return VideoFacts(width: info.width, height: info.height, durationMs: info.durationMillis);
  }

  /// Compresses [source] into the file [target] as [encoding] says: the
  /// longest side at most [VideoEncoding.maxSide], never enlarged. How far
  /// it is goes to [onProgress], 0 to 1. Throws [AttachmentNotPrepared] when
  /// the platform cannot convert the file, and [AttachmentPreparingCancelled]
  /// once [cancel] completes.
  ///
  /// With [fastStart], the default, the index of the file comes before the
  /// picture and sound, so a link to it plays while it downloads. Without
  /// it the index goes at the end and no space is kept for it: the smallest
  /// file, for a message with a size limit.
  ///
  /// With [sound], the sound is made of one channel at its sample rate and
  /// bitrate, in place of [VideoEncoding.audioBitrate] alone: the small sound
  /// of a video for a message with a size limit.
  Future<File> compress(
    File source,
    File target,
    VideoEncoding encoding, {
    void Function(double progress)? onProgress,
    Future<void>? cancel,
    bool fastStart = true,
    AudioEncoding? sound,
  }) async {
    final facts = await inspect(source);
    final (width, height) = targetSize(facts.width, facts.height, encoding.maxSide);

    // The plugin names its output itself, inside the folder it is given: a
    // folder of its own, so what it leaves behind is removed whole.
    final workFolder = Directory('${target.parent.path}/video_work');
    if (await workFolder.exists()) await workFolder.delete(recursive: true);
    await workFolder.create(recursive: true);

    final plugin = _plugin();
    final done = Completer<VVideoCompressionResult?>();
    var cancelled = false;
    unawaited(
      cancel?.then((_) {
        if (done.isCompleted) return;
        cancelled = true;
        // Not waited for: the plugin's own call does not return after it.
        unawaited(plugin.cancelCompression().catchError((Object e) => _logger.fine('Cancel failed: $e')));
        done.complete(null);
      }),
    );
    unawaited(
      plugin
          .compressVideo(
            source.path,
            VVideoCompressionConfig(
              quality: VVideoCompressQuality.medium,
              outputPath: workFolder.path,
              // What goes is always the converted file: its format is known,
              // and it carries none of the original's metadata.
              fallbackToOriginalIfNotSmaller: false,
              // Read on Android only: iOS always writes the index first and
              // keeps no space for it, so there is nothing to save there.
              useFastStart: fastStart,
              advanced: VVideoAdvancedConfig(
                // Asked for by name: left to itself the plugin takes H.265
                // wherever the device encodes it at the size asked - a small
                // frame at a low bitrate always - and that plays on far
                // fewer phones and in no browser without the hardware for it.
                videoCodec: VVideoCodec.h264,
                videoBitrate: encoding.videoBitrate,
                // The sound is always re-encoded at it, on both platforms.
                audioBitrate: sound?.bitrate ?? encoding.audioBitrate,
                audioSampleRate: sound?.sampleRate,
                audioChannels: sound != null ? 1 : null,
                customWidth: width,
                customHeight: height,
              ),
            ),
            onProgress: onProgress == null ? null : (progress) => onProgress(progress.clamp(0.0, 1.0)),
          )
          .then<void>(
            (result) {
              if (!done.isCompleted) done.complete(result);
            },
            onError: (Object e, StackTrace s) {
              if (!done.isCompleted) done.completeError(e, s);
            },
          ),
    );

    try {
      final VVideoCompressionResult? result;
      try {
        result = await done.future;
      } catch (e) {
        throw AttachmentNotPrepared('video_not_converted: $e');
      }
      if (cancelled) throw const AttachmentPreparingCancelled();
      if (result == null) throw const AttachmentNotPrepared('video_not_converted');

      final output = File(result.compressedFilePath);
      if (!await output.exists()) throw const AttachmentNotPrepared('video_output_missing');
      if (await target.exists()) await target.delete();
      return await output.rename(target.path);
    } finally {
      try {
        if (await workFolder.exists()) await workFolder.delete(recursive: true);
      } on FileSystemException catch (e) {
        _logger.warning('The work folder of a video was not removed', e);
      }
    }
  }

  /// Writes a frame of [source] as a JPEG into [folder], its longest side at
  /// most [frameSide], turned upright: what a thumbnail is made from. Throws
  /// [AttachmentNotPrepared] when the platform gives none.
  Future<File> frame(File source, Directory folder) async {
    final VVideoThumbnailResult? result;
    try {
      result = await _plugin().getVideoThumbnail(
        source.path,
        VVideoThumbnailConfig(maxWidth: frameSide, maxHeight: frameSide, quality: 90, outputPath: folder.path),
      );
    } catch (e) {
      throw AttachmentNotPrepared('video_frame_not_read: $e');
    }
    if (result == null) throw const AttachmentNotPrepared('video_frame_not_read');
    return File(result.thumbnailPath);
  }

  /// Writes a frame of the video at [link] into [folder] as [frame] does of a
  /// file, read by the link without fetching the file: the platform's
  /// extractor reads the header and the first key frame by ranges. Throws
  /// [AttachmentNotPrepared] when the platform gives none - the link refused,
  /// not a video, no frame within the plugin's time. The link carries its
  /// token: it is handed to the plugin and never logged here.
  Future<File> frameFromLink(Uri link, Directory folder) async {
    final VVideoThumbnailResult? result;
    try {
      result = await _plugin().getVideoThumbnailFromUrl(
        link.toString(),
        VVideoThumbnailConfig(maxWidth: frameSide, maxHeight: frameSide, quality: 90, outputPath: folder.path),
      );
    } catch (e) {
      throw AttachmentNotPrepared('video_frame_not_read: ${e.runtimeType}');
    }
    if (result == null) throw const AttachmentNotPrepared('video_frame_not_read');
    return File(result.thumbnailPath);
  }

  /// The size a video shown as [width] by [height] is converted to, so that
  /// its longest side is at most [maxSide]: the proportions kept, nothing
  /// enlarged, both sides even, as the encoder asks.
  static (int, int) targetSize(int width, int height, int maxSide) {
    final longest = width > height ? width : height;
    if (longest <= maxSide) return (_even(width.toDouble()), _even(height.toDouble()));
    final scale = maxSide / longest;
    return (_even(width * scale), _even(height * scale));
  }

  static int _even(double side) {
    final rounded = (side / 2).round() * 2;
    return rounded < 2 ? 2 : rounded;
  }
}
