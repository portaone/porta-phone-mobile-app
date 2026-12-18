import 'dart:async';
import 'dart:io';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:logging/logging.dart';

import 'package:webtrit_phone/features/messaging/models/attachment_shrinking.dart';

import 'attachment_preparer.dart' show AttachmentNotPrepared, AttachmentPreparingCancelled;

final _logger = Logger('AudioCompressor');

/// The call that converts a sound file into AAC in an m4a file; the
/// plugin's own by default.
typedef AudioConvert = Future<String> Function(
  String inputPath,
  String outputPath, {
  required AudioFormat format,
  int? sampleRate,
  int? channels,
  FormatOptions? options,
  ProgressCallback? onProgress,
  AudioCancelToken? cancelToken,
});

/// The call that reads what a sound file is; the plugin's own by default.
typedef AudioInfoRead = Future<AudioInfo> Function(String path);

/// Makes a sound file smaller before it is sent where a message has a size:
/// the one place the app talks to the `audio_decoder` plugin (MediaCodec on
/// Android, AVFoundation on iOS), so the plugin can be replaced without
/// touching who asks.
///
/// What the plugin was found to do, and what this class does about it:
/// - asked for neither, it keeps the sample rate and the channels of the
///   source whatever the bitrate: both are always given here, one channel;
/// - a file it cannot read (ALAC, WMA, what is no sound at all; on iOS also
///   a file whose name has no extension or the wrong one, which the app's
///   copy keeps as it was picked) is an exception of its own, and no file is
///   left: it is one of ours here ([AttachmentNotPrepared.notConverted]),
///   and the sound does not go;
/// - a cancel ends the call with an exception marked so, and leaves no file.
class AudioCompressor {
  const AudioCompressor({
    AudioConvert convert = AudioDecoder.convertTo,
    AudioInfoRead readInfo = AudioDecoder.getAudioInfo,
  }) : _convert = convert,
       _readInfo = readInfo;

  final AudioConvert _convert;
  final AudioInfoRead _readInfo;

  /// Whether the plugin reads [source] as a sound: asked when a file is
  /// picked for a message with a size, so that one it cannot convert is
  /// refused there. A file it reads may still fail to convert (ALAC on
  /// Android): [compress] says so then.
  Future<bool> reads(File source) async {
    try {
      await _readInfo(source.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Converts [source] into the m4a file [target] as [encoding] says, one
  /// channel. How far it is goes to [onProgress], 0 to 1. Throws
  /// [AttachmentNotPrepared] when the platform cannot convert the file, and
  /// [AttachmentPreparingCancelled] once [cancel] completes.
  Future<File> compress(
    File source,
    File target,
    AudioEncoding encoding, {
    void Function(double progress)? onProgress,
    Future<void>? cancel,
  }) async {
    final token = AudioCancelToken();
    unawaited(cancel?.then((_) => token.cancel()));
    try {
      if (await target.exists()) await target.delete();
      final written = await _convert(
        source.path,
        target.path,
        format: AudioFormat.m4a,
        sampleRate: encoding.sampleRate,
        channels: 1,
        options: M4aOptions(bitRate: encoding.bitrate),
        onProgress: onProgress == null ? null : (progress) => onProgress(progress.clamp(0.0, 1.0)),
        cancelToken: token,
      );
      return File(written);
    } on AudioDecoderException catch (e) {
      if (e.isCancelled) throw const AttachmentPreparingCancelled();
      _logger.warning('A sound was not converted: $e');
      throw AttachmentNotPrepared.notConverted;
    } catch (e) {
      if (token.isCancelled) throw const AttachmentPreparingCancelled();
      _logger.warning('A sound was not converted: $e');
      throw AttachmentNotPrepared.notConverted;
    }
  }
}
